import { mockRows, mockReadyChecks } from "./mock-data.js";
import { readyItemState } from "./queue-utils.js";

export const API_URL = "https://qalqydxztrmujbzixulr.supabase.co/functions/v1/dustin-diesel-demo-api";
const isMock = new URLSearchParams(window.location.search).get("mock") === "1";
let mockState = structuredClone(mockRows);

function sessionToken() { return sessionStorage.getItem("dd_demo_token") ?? ""; }

async function liveRequest(payload, authenticated=true) {
  const headers = { "Content-Type":"application/json" };
  if (authenticated && sessionToken()) headers.Authorization = `Bearer ${sessionToken()}`;
  const response = await fetch(API_URL, { method:"POST", headers, body:JSON.stringify(payload) });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.error || `Request failed (${response.status})`);
  return data;
}

function mockHeader(row) {
  return {
    ready_check_id:row.ready_check_id, work_item_id:row.work_item_id,
    ready_check_result:row.ready_check_result,
    blocked_reason:row.status === "Blocked" ? "One or more prerequisite controls failed." : null,
    verification_required:row.verification_required,
    verification_reason:row.verification_reason,
    ready_check_next_action:row.next_action,
    candidate_code:row.candidate_code, candidate_name:row.candidate_name,
    requirement_name:row.requirement_name, pathway_type:row.pathway_type, work_status:row.status,
  };
}

async function mockRequest(payload) {
  await new Promise((resolve) => setTimeout(resolve, 40));
  const action = payload.action;
  if (action === "login") {
    if (String(payload.username).toLowerCase() !== "mak" || String(payload.pin) !== "2468") throw new Error("Invalid demo credentials");
    return { token:"mock-demo-token", user:{ id:"mak-demo", name:"Mak", role:"trainer_assessor" }, demo:{site:"Perth Training", synthetic_only:true} };
  }
  if (action === "meta") return { user:{id:"mak-demo",name:"Mak",role:"trainer_assessor"}, config:[], sync:[{event_type:"Mock UI verification",completed_at:"2026-08-26T08:00:00+08:00",sync_state:"Current"}] };
  if (action === "queue") return { user:{id:"mak-demo",name:"Mak",role:"trainer_assessor"}, rows:structuredClone(mockState) };
  if (action === "ready_check") {
    const row = mockState.find((item) => item.work_item_id === payload.work_item_id);
    if (!row) throw new Error("Ready Check not found");
    return { header:mockHeader(row), items:structuredClone(mockReadyChecks[row.work_item_id] ?? []) };
  }
  if (action === "evaluate_ready_check") {
    const row = mockState.find((item) => item.work_item_id === payload.work_item_id);
    const items = mockReadyChecks[payload.work_item_id] ?? [];
    const failures = items.filter((item) => item.is_required && item.is_met === false);
    const verification = items.filter((item) => item.is_required && readyItemState(item) === "Verification Required");
    if (failures.length) { row.status="Blocked"; row.ready_check_result="Blocked"; row.blocking_prerequisite=true; row.next_action="Resolve every failed prerequisite and rerun Candidate Ready Check."; }
    else if (verification.length) { row.status="Query"; row.ready_check_result="Pending"; row.verification_required=true; row.verification_reason="Verification required: stale or unavailable evidence."; row.next_action="Verify source evidence and rerun Candidate Ready Check."; }
    else { row.status="Ready"; row.ready_check_result="Ready"; row.verification_required=false; row.next_action="Start planned pathway when trainer is ready"; }
    return { result:{ status:row.status, result:row.ready_check_result, failed_controls:failures.length, freshness_issues:verification.length } };
  }
  if (action === "transition") {
    const row = mockState.find((item) => item.work_item_id === payload.work_item_id);
    if (!row) throw new Error("Work item not found");
    if (row.status === "Blocked" && payload.target_status === "In Progress") throw new Error("Blocked work cannot move to In Progress. Resolve failed prerequisites and rerun Candidate Ready Check.");
    if (row.status === "Delivered" && payload.target_status === "Closed") throw new Error("Delivered cannot jump directly to Closed.");
    if (row.status === "Ready to File" && payload.target_status === "Closed") throw new Error("Ready to File cannot become Closed before Filed or Sent.");
    if (payload.target_status === "In Progress" && !(row.status === "Ready" && row.ready_check_result === "Ready" && !row.verification_required)) throw new Error("Only Ready work with a passed Ready Check can start.");
    const previous_status=row.status; row.status=payload.target_status;
    return { result:{work_item_id:row.work_item_id,previous_status,status:row.status,changed:true,actor:"Mak"} };
  }
  throw new Error("Unknown mock action");
}

export async function requestApi(payload, authenticated=true) {
  return isMock ? mockRequest(payload) : liveRequest(payload, authenticated);
}

export function saveSession(result) {
  sessionStorage.setItem("dd_demo_token", result.token);
  sessionStorage.setItem("dd_demo_user", JSON.stringify(result.user));
}
export function clearSession() { sessionStorage.removeItem("dd_demo_token"); sessionStorage.removeItem("dd_demo_user"); }
export function getSessionUser() { try { return JSON.parse(sessionStorage.getItem("dd_demo_user") || "null"); } catch { return null; } }
export function hasSession() { return Boolean(sessionToken()); }
export const testMode = isMock;
