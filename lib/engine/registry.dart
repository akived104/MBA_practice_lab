import 'capacity_engine.dart';
import 'engine.dart';
import 'erp_engine.dart';
import 'ev_turnaround_engine.dart';
import 'expansion_engine.dart';
import 'launch_engine.dart';
import 'negotiation_engine.dart';
import 'pricing_engine.dart';
import 'startup_engine.dart';
import 'supply_chain_engine.dart';
import 'team_engine.dart';
import 'working_capital_engine.dart';

/// All rules engines available in this build, by scenario id.
final Map<String, ScenarioEngine> engines = {
  WorkingCapitalEngine.id: WorkingCapitalEngine(),
  PricingEngine.id: PricingEngine(),
  CapacityEngine.id: CapacityEngine(),
  ErpEngine.id: ErpEngine(),
  ExpansionEngine.id: ExpansionEngine(),
  LaunchEngine.id: LaunchEngine(),
  SupplyChainEngine.id: SupplyChainEngine(),
  StartupEngine.id: StartupEngine(),
  NegotiationEngine.id: NegotiationEngine(),
  TeamEngine.id: TeamEngine(),
  EvTurnaroundEngine.id: EvTurnaroundEngine(),
};

ScenarioEngine engineFor(String scenarioId) {
  final e = engines[scenarioId];
  if (e == null) throw ArgumentError('Unknown scenario: $scenarioId');
  return e;
}
