// A scripted stand-in for Claude, so the agent's tool loop can be run and
// shown without an API key. It follows fixed rules; the real agent decides
// for itself. Used by `node demo/run_agent.mjs --mock` only.
let n = 0;
const id = () => `toolu_mock_${++n}`;
const text = (t) => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: t }] });
const use = (...calls) => ({
  stop_reason: 'tool_use',
  content: calls.map(([name, input]) => ({ type: 'tool_use', id: id(), name, input })),
});

function toolResults(messages) {
  const byName = {};
  const names = {};
  for (const m of messages) {
    if (!Array.isArray(m.content)) continue;
    for (const b of m.content) {
      if (b.type === 'tool_use') names[b.id] = b.name;
      if (b.type === 'tool_result') {
        try { byName[names[b.tool_use_id]] = JSON.parse(b.content); } catch { byName[names[b.tool_use_id]] = b.content; }
      }
    }
  }
  return byName;
}

export function mockClient() {
  return { beta: { messages: { async create(p) {
    const msgs = p.messages;
    const firstNew = msgs.map((m) => typeof m.content === 'string').lastIndexOf(true);
    const turn = msgs.slice(firstNew);
    const said = String(msgs[firstNew].content).toLowerCase();
    const r = toolResults(turn);
    const prevCoach = [...msgs.slice(0, firstNew)].reverse().find((m) => m.role === 'assistant');
    const askedDrill = prevCoach && String(prevCoach.content).startsWith('Drill');

    if (askedDrill) {
      if (!r.get_concept_mastery) return use(['get_concept_mastery', {}]);
      if (!turn.some((m) => Array.isArray(m.content) && m.content.some((b) => b.name === 'record_drill_score'))) {
        const c = r.get_concept_mastery.concepts[0];
        const score = /\d/.test(said) ? 4 : 2;
        return use(['record_drill_score', { concept_id: c.id, question: String(prevCoach.content), score,
          feedback: score >= 4 ? 'Good: you quantified the effect and named a response. Also weigh the sales you might lose by tightening credit.' : 'Put a number on it: work out the cash tied up before explaining it.' }]);
      }
      return text('Thanks. I have recorded that drill score on your Progress page. Want another question, or shall we move to the next step of your plan?');
    }
    if (said.includes('case')) {
      if (!r.list_simulations) return use(['list_simulations', { subject: null }], ['get_concept_mastery', {}]);
      const made = turn.some((m) => Array.isArray(m.content) && m.content.some((b) => b.name === 'create_practice_case'));
      if (!made) {
        const sim = r.list_simulations.find((s) => s.id === 'growing-sales-shrinking-cash' && s.attempts) ?? r.list_simulations.find((s) => s.attempts) ?? r.list_simulations[0];
        const weak = r.get_concept_mastery?.weakConcepts?.[0];
        return use(['create_practice_case', {
          scenario_id: sim.id,
          title: `Kesar Home Essentials: ${sim.title}`,
          company: 'Kesar Home Essentials',
          market: 'Modern trade in western India',
          setting: 'Orders from two supermarket chains have doubled in a quarter, but both pay on long credit and the warehouse is filling up.',
          twist: 'Your biggest customer is asking for even longer credit terms.',
          difficulty: 'harder',
          concept_id: weak?.id ?? '',
          reason: `You have played ${sim.title}, so this case uses the same model with a new company and alternative conditions.`,
        }]);
      }
      return text('Here is a new case on the model you already know, at a harder level: Kesar Home Essentials, with a customer pushing for longer credit. Start it when you are ready, and tell me how you plan to protect cash in month 1.');
    }
    if (said.includes('drill')) {
      if (!r.get_concept_mastery) return use(['get_concept_mastery', {}]);
      const c = r.get_concept_mastery.weakConcepts[0] ?? r.get_concept_mastery.concepts[0];
      return text(`Drill on ${c.name ?? c.id}: monthly sales are ₹20 L and customers start paying in 60 days instead of 45. How much extra cash is tied up in receivables, and what would you do about it?`);
    }
    if (!r.get_learner_overview) {
      return use(['get_learner_overview', {}], ['get_concept_mastery', {}], ['list_attempts', {}], ['list_simulations', { subject: null }]);
    }
    const planned = turn.some((m) => Array.isArray(m.content) && m.content.some((b) => b.name === 'propose_practice_plan'));
    const attempts = r.list_attempts ?? [];
    const sims = r.list_simulations ?? [];
    const concepts = r.get_concept_mastery?.concepts ?? [];
    const open = sims.filter((s) => !s.attempts);
    if (!planned) {
      const steps = [];
      if (concepts[0]) steps.push({ kind: 'drill', scenario_id: null, attempt_id: null, concept_id: concepts[0].id, why: `${concepts[0].name ?? concepts[0].id} comes up in both of your attempts.` });
      if (attempts[0]) steps.push({ kind: 'boardroom', scenario_id: null, attempt_id: attempts[0].id, concept_id: null, why: `Defend your ${attempts[0].title} decisions in front of the board.` });
      for (const s of open.slice(0, 2)) steps.push({ kind: 'simulation', scenario_id: s.id, attempt_id: null, concept_id: null, why: `${s.title} covers a subject you have not practised yet.` });
      return use(['propose_practice_plan', { title: 'Next two weeks: cash, then a new subject', summary: 'Built from your two finished attempts and the subjects you have not tried.', steps }]);
    }
    const a = attempts[0];
    return text(`Hi. I looked at your progress and your ${a ? `${a.title} attempt (${a.result})` : 'attempts'}. You reflect after every round, which is great, but your forecasts were often far from the results. I have put together a plan: start with the drill, then defend your decisions in a Boardroom Challenge. Shall we begin with the drill?`);
  } } } };
}
