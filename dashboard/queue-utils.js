export const ALL = "All";

export function normalize(value) {
  return String(value ?? "").trim().toLowerCase();
}

export function uniqueValues(rows, key) {
  return [...new Set(rows.map((row) => row[key]).filter(Boolean))].sort((a, b) => String(a).localeCompare(String(b)));
}

export function dueBucket(row, now = new Date()) {
  if (!row.due_date) return "No due date";
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const due = new Date(`${row.due_date}T00:00:00`);
  const diffDays = Math.ceil((due - today) / 86400000);
  if (diffDays < 0) return "Overdue";
  if (diffDays <= 7) return "Next 7 days";
  if (diffDays <= 30) return "Next 30 days";
  return "Later";
}

export function filterQueue(rows, filters = {}, search = "", now = new Date()) {
  const needle = normalize(search);
  return rows.filter((row) => {
    const searchable = `${row.candidate_name ?? ""} ${row.candidate_code ?? ""} ${row.requirement_name ?? ""} ${row.requirement_code ?? ""}`.toLowerCase();
    if (needle && !searchable.includes(needle)) return false;

    const pairs = [
      ["status", "status"],
      ["priority", "priority"],
      ["pathway", "pathway_type"],
      ["department", "department_name"],
      ["role", "role_name"],
      ["availability", "availability_state"],
      ["source", "source_system"],
      ["owner", "owner_name"],
    ];

    for (const [filterKey, rowKey] of pairs) {
      const selected = filters[filterKey];
      if (selected && selected !== ALL && row[rowKey] !== selected) return false;
    }

    if (filters.due && filters.due !== ALL && dueBucket(row, now) !== filters.due) return false;
    return true;
  });
}

export function freshnessLabel(row) {
  const state = row.sync_state ?? "Manual";
  if (["Stale", "Failed", "Pending", "Query"].includes(state)) return "Verification Required";
  return state === "Current" ? "Current" : "Manual";
}

export function readyItemState(item) {
  if (!item.is_required) return "Not required";
  if (["Stale", "Failed", "Pending", "Query"].includes(item.sync_state)) return "Verification Required";
  if (item.is_met === false) return "Missing";
  if (item.is_met == null) return "Verification Required";
  return "Complete";
}

export function canStart(row) {
  return row.status === "Ready" && row.ready_check_result === "Ready" && !row.verification_required;
}

export function formatDate(value) {
  if (!value) return "—";
  const date = value.length === 10 ? new Date(`${value}T00:00:00`) : new Date(value);
  if (Number.isNaN(date.getTime())) return "—";
  return new Intl.DateTimeFormat("en-AU", { day: "2-digit", month: "short", year: "numeric" }).format(date);
}

export function formatDateTime(value) {
  if (!value) return "Not available";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "Not available";
  return new Intl.DateTimeFormat("en-AU", { day: "2-digit", month: "short", hour: "2-digit", minute: "2-digit" }).format(date);
}
