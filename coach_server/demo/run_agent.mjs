// Run the practice coach agent in a terminal, without the app.
//
//   node demo/run_agent.mjs            uses Claude (needs ANTHROPIC_API_KEY
//                                      or `ant auth login`)
//   node demo/run_agent.mjs --mock     uses a scripted stand-in for Claude,
//                                      so the tool loop can be seen for free
//   node demo/run_agent.mjs --learner path/to/snapshot.json
//
// Type a message to the coach, or press Enter to let it open the session.
// The demo prints which tools the agent called, the actions it took (plan
// cards, simulation buttons, drill scores) and its reply.
import { readFileSync } from 'node:fs';
import { createInterface } from 'node:readline/promises';
import { stdin, stdout, argv } from 'node:process';

import { createCoach } from '../server.mjs';
import { mockClient } from './mock_client.mjs';

const arg = (name) => {
  const i = argv.indexOf(name);
  return i === -1 ? null : argv[i + 1];
};
const mock = argv.includes('--mock');
const learnerPath = arg('--learner') ?? new URL('./sample_learner.json', import.meta.url);
const learner = JSON.parse(readFileSync(learnerPath, 'utf8'));

const coach = createCoach(mock ? { client: mockClient() } : {});
const turns = [];
async function coachTurn() {
  process.stdout.write('\nCoach is looking at your data...\n');
  try {
    const out = await coach.agent({ learner, turns });
    console.log(`  tools called: ${out.looked.join(', ') || 'none'}`);
    for (const a of out.actions) {
      if (a.type === 'plan') {
        console.log(`  [plan card] ${a.title}: ${a.summary}`);
        a.steps.forEach((s, i) => console.log(`     ${i + 1}. ${s.kind} ${s.scenarioId ?? s.conceptId ?? s.attemptId ?? ''} - ${s.why}`));
      } else if (a.type === 'open_simulation') {
        console.log(`  [open button] ${a.scenarioId}: ${a.reason}`);
      } else if (a.type === 'drill_score') {
        console.log(`  [drill score] ${a.conceptId}: ${a.score}/5 - ${a.feedback}`);
      } else if (a.type === 'practice_case') {
        console.log(`  [practice case] ${a.title} (${a.difficulty}, runs on ${a.scenarioId})`);
        console.log(`     ${a.company} · ${a.market}: ${a.setting}`);
        console.log(`     What is different: ${a.twist}`);
      }
    }
    console.log(`\nCoach: ${out.reply}`);
    turns.push({ role: 'coach', text: out.reply });
  } catch (e) {
    console.error(`\nError: ${e.message}`);
    if (turns.length === 0) process.exit(1);
  }
}

console.log(`Practice coach agent demo (${mock ? 'scripted stand-in' : 'Claude'}). Ctrl+C to quit.`);
await coachTurn();
const rl = createInterface({ input: stdin, output: stdout, terminal: stdin.isTTY });
stdout.write('\nYou: ');
for await (const line of rl) {
  if (line.trim()) {
    if (!stdin.isTTY) console.log(line);
    turns.push({ role: 'student', text: line.trim() });
    await coachTurn();
  }
  stdout.write('\nYou: ');
}
