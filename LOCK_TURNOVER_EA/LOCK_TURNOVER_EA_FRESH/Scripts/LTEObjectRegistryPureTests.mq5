#property strict
#property script_show_inputs
#property version   "1.00"
#property description "Безопасные in-memory проверки LTEObjectRegistry; без файлов и торговли."

#include "../Include/LTE/LTEObjectRegistry.mqh"

int g_passed = 0;
int g_failed = 0;

void Check(const string test_id, const bool condition, const string details)
{
   if(condition)
   {
      g_passed++;
      Print("[PASS] ", test_id, " | ", details);
   }
   else
   {
      g_failed++;
      Print("[FAIL] ", test_id, " | ", details);
   }
}

void FillBaseEntry(LTE_ObjectRegistryEntry &entry,
                   const LTE_CycleIdentity &identity,
                   const ulong sequence,
                   const LTE_OBJECT_TYPE object_type,
                   const ulong object_id)
{
   entry.version = LTE_OBJECT_REGISTRY_VERSION;
   entry.cycle_id = identity.cycle_id;
   entry.symbol = identity.symbol;
   entry.magic = identity.magic;
   entry.account_login = (long)AccountInfoInteger(ACCOUNT_LOGIN);
   entry.account_server = AccountInfoString(ACCOUNT_SERVER);
   entry.sequence = sequence;
   entry.object_type = object_type;
   entry.object_id = object_id;
   entry.related_order_id = 0;
   entry.related_deal_id = 0;
   entry.related_position_id = 0;
   entry.source = LTE_OBJECT_SOURCE_HISTORY;
   entry.event_time_msc = (long)TimeCurrent() * 1000;
}

void OnStart()
{
   Print("=== LTE Object Registry: SAFE IN-MEMORY TESTS ===");
   Print("No registry file access. No trade requests. No position/order changes.");

   LTE_CycleIdentity identity;
   string error = "";
   bool identity_ok = LTE_InitCycleIdentity("TESTCYCLE01", _Symbol, 987654,
                                              (long)TimeCurrent(),
                                              identity, error);
   Check("IDN-001", identity_ok, identity_ok ? "valid test identity" : error);

   Check("IDN-002", LTE_IsSafeIdentityToken("TESTCYCLE01"),
         "safe Cycle ID accepted");
   Check("IDN-003", !LTE_IsSafeIdentityToken("bad id"),
         "Cycle ID containing a space rejected");

   string payload = "1\tTESTCYCLE01\tEURUSD\t987654";
   uint checksum_a = LTE_ObjectRegistryChecksumText(payload);
   uint checksum_b = LTE_ObjectRegistryChecksumText(payload);
   uint checksum_changed = LTE_ObjectRegistryChecksumText(payload + "X");
   Check("SUM-001", checksum_a == checksum_b,
         "same payload produces same checksum");
   Check("SUM-002", checksum_a != checksum_changed,
         "changed payload changes checksum");

   LTE_ObjectRegistryEntry order;
   FillBaseEntry(order, identity, 1, LTE_OBJECT_ORDER, 70001);
   Check("VAL-001", LTE_ObjectRegistryValidEntry(order, identity, error),
         "ORDER with zero relation fields accepted");

   LTE_ObjectRegistryEntry bad_order = order;
   bad_order.related_position_id = 80001;
   Check("VAL-002", !LTE_ObjectRegistryValidEntry(bad_order, identity, error),
         "ORDER with downstream relation rejected");

   LTE_ObjectRegistryEntry deal;
   FillBaseEntry(deal, identity, 2, LTE_OBJECT_DEAL, 90001);
   deal.related_order_id = 70001;
   deal.related_position_id = 80001;
   Check("VAL-003", LTE_ObjectRegistryValidEntry(deal, identity, error),
         "DEAL with both required links accepted");

   LTE_ObjectRegistryEntry deal_without_order = deal;
   deal_without_order.related_order_id = 0;
   Check("VAL-004",
         !LTE_ObjectRegistryValidEntry(deal_without_order, identity, error),
         "DEAL without DEAL_ORDER rejected");

   LTE_ObjectRegistryEntry deal_without_position = deal;
   deal_without_position.related_position_id = 0;
   Check("VAL-005",
         !LTE_ObjectRegistryValidEntry(deal_without_position, identity, error),
         "DEAL without DEAL_POSITION_ID rejected");

   LTE_ObjectRegistryEntry deal_reserved = deal;
   deal_reserved.related_deal_id = 12345;
   Check("VAL-006",
         !LTE_ObjectRegistryValidEntry(deal_reserved, identity, error),
         "reserved related_deal_id rejected");

   LTE_ObjectRegistryEntry position;
   FillBaseEntry(position, identity, 3, LTE_OBJECT_POSITION, 80001);
   Check("VAL-007",
         LTE_ObjectRegistryValidEntry(position, identity, error),
         "POSITION with zero relation fields accepted");

   LTE_ObjectRegistryEntry graph[];
   ArrayResize(graph, 4);
   graph[0] = order;
   graph[0].sequence = 1;
   graph[1] = position;
   graph[1].sequence = 2;

   graph[2] = deal;
   graph[2].sequence = 3;
   graph[2].object_id = 90001;

   graph[3] = deal;
   graph[3].sequence = 4;
   graph[3].object_id = 90002;

   int unresolved_orders = -1;
   int unresolved_positions = -1;
   error = "";
   bool graph_ok = LTE_ObjectRegistryValidateGraph(graph, 4, identity,
                                                     unresolved_orders,
                                                     unresolved_positions,
                                                     error);
   Check("GRA-001", graph_ok && unresolved_orders == 0 &&
                    unresolved_positions == 0,
         "two partial-fill DEAL records resolve to one ORDER and POSITION");

   LTE_ObjectRegistryEntry missing_order_graph[];
   ArrayResize(missing_order_graph, 2);
   missing_order_graph[0] = position;
   missing_order_graph[1] = deal;
   missing_order_graph[1].related_order_id = 79999;
   error = "";
   bool missing_order_graph_ok =
      LTE_ObjectRegistryValidateGraph(missing_order_graph, 2, identity,
                                      unresolved_orders,
                                      unresolved_positions, error);
   Check("GRA-002", missing_order_graph_ok &&
                    unresolved_orders == 1 &&
                    unresolved_positions == 0,
         "missing ORDER counted as unresolved");

   LTE_ObjectRegistryEntry missing_position_graph[];
   ArrayResize(missing_position_graph, 2);
   missing_position_graph[0] = order;
   missing_position_graph[1] = deal;
   missing_position_graph[1].related_position_id = 89999;
   error = "";
   bool missing_position_graph_ok =
      LTE_ObjectRegistryValidateGraph(missing_position_graph, 2, identity,
                                      unresolved_orders,
                                      unresolved_positions, error);
   Check("GRA-003", missing_position_graph_ok &&
                    unresolved_orders == 0 &&
                    unresolved_positions == 1,
         "missing POSITION counted as unresolved");

   LTE_CycleIdentity other_identity;
   string other_error = "";
   bool other_identity_ok =
      LTE_InitCycleIdentity("TESTCYCLE02", _Symbol, 987655,
                            (long)TimeCurrent(), other_identity, other_error);

   LTE_ObjectRegistryEntry cross_owner_graph[];
   ArrayResize(cross_owner_graph, 2);
   cross_owner_graph[0] = order;
   cross_owner_graph[1] = deal;
   cross_owner_graph[1].related_order_id = 70001;
   cross_owner_graph[0].cycle_id = "TESTCYCLE02";
   cross_owner_graph[0].magic = 987655;
   error = "";
   bool cross_owner_graph_ok =
      LTE_ObjectRegistryValidateGraph(cross_owner_graph, 2, identity,
                                      unresolved_orders,
                                      unresolved_positions, error);
   Check("GRA-004", other_identity_ok && !cross_owner_graph_ok,
         "cross-cycle ORDER edge rejected");

   Print("=== SUMMARY: PASS=", g_passed,
         " FAIL=", g_failed, " ===");
   if(g_failed == 0)
      Print("IN-MEMORY TEST SET PASSED. This does NOT certify file I/O, locks, crash recovery or broker reconciliation.");
   else
      Print("IN-MEMORY TEST SET FAILED. Do not proceed to Inventory integration.");
}
