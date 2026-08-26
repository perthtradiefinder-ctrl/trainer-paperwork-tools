const base = {
  department_name: "Operations",
  role_name: "Loader Operator",
  availability_state: "On Site",
  priority: "Normal",
  source_system: "STEMS One (Mock)",
  source_timestamp: "2026-08-26T07:30:00+08:00",
  last_sync_at: "2026-08-26T07:30:00+08:00",
  sync_state: "Current",
  owner_name: "Mak",
  blocking_prerequisite: false,
  verification_required: false,
  verification_reason: null,
};

export const mockRows = [
  { ...base, person_id:"p-001", work_item_id:"w-readycheck", candidate_code:"DD-DEMO-001", candidate_name:"Avery Demo-Ridge", requirement_name:"Loader VOC (Demo)", requirement_code:"VOC-LOAD", pathway_type:"VOC", due_date:"2026-08-27", expiry_date:"2027-03-24", status:"Ready Check Required", next_action:"Run Candidate Ready Check", ready_check_id:"rc-readycheck", ready_check_result:"Pending", priority:"High" },
  { ...base, person_id:"p-003", work_item_id:"w-blocked", candidate_code:"DD-DEMO-003", candidate_name:"Casey Demo-Ridge", requirement_name:"Mobile Plant Training Permit (Demo)", requirement_code:"PERMIT-PLANT", pathway_type:"Training Permit", due_date:"2026-08-24", expiry_date:"2026-08-14", status:"Blocked", next_action:"Resolve blocking prerequisite before assessment", ready_check_id:"rc-blocked", ready_check_result:"Blocked", priority:"Critical", blocking_prerequisite:true },
  { ...base, person_id:"p-010", work_item_id:"w-query", candidate_code:"DD-DEMO-010", candidate_name:"Riley Demo-Ridge", requirement_name:"Excavator SME-supported VOC (Demo)", requirement_code:"SME-EXC", pathway_type:"SME-supported VOC", due_date:"2026-08-28", expiry_date:null, status:"Query", next_action:"Resolve query before progression", ready_check_id:"rc-query", ready_check_result:"Pending", verification_required:true, verification_reason:"LMS source is stale", sync_state:"Stale", last_sync_at:"2026-08-23T08:00:00+08:00" },
  { ...base, person_id:"p-002", work_item_id:"w-ready", candidate_code:"DD-DEMO-002", candidate_name:"Blake Demo-Ridge", requirement_name:"Excavator SME-supported VOC (Demo)", requirement_code:"SME-EXC", pathway_type:"SME-supported VOC", due_date:"2026-08-29", expiry_date:"2027-03-24", status:"Ready", next_action:"Start planned pathway when trainer is ready", ready_check_id:"rc-ready", ready_check_result:"Ready" },
  { ...base, person_id:"p-004", work_item_id:"w-progress", candidate_code:"DD-DEMO-004", candidate_name:"Devon Demo-Ridge", requirement_name:"Loader Operator Proficiency (Demo)", requirement_code:"OPA-LOAD", pathway_type:"Operator Proficiency", due_date:"2026-08-30", expiry_date:"2027-03-24", status:"In Progress", next_action:"Complete remaining assessment steps", ready_check_id:"rc-progress", ready_check_result:"Ready", department_name:"Maintenance", role_name:"Mobile Plant Maintainer" },
  { ...base, person_id:"p-005", work_item_id:"w-delivered", candidate_code:"DD-DEMO-005", candidate_name:"Emery Demo-Ridge", requirement_name:"Field Interaction (Demo)", requirement_code:"FIELD-INT", pathway_type:"Field Interaction", due_date:"2026-08-25", expiry_date:"2027-03-24", status:"Delivered", next_action:"Check paperwork completeness", ready_check_id:"rc-delivered", ready_check_result:"Ready" },
  { ...base, person_id:"p-007", work_item_id:"w-file", candidate_code:"DD-DEMO-007", candidate_name:"Harper Demo-Ridge", requirement_name:"Mobile Plant NRT Pathway (Demo)", requirement_code:"NRT-PLANT", pathway_type:"NRT", due_date:"2026-09-01", expiry_date:"2027-03-24", status:"Ready to File", next_action:"File or send evidence to the approved destination", ready_check_id:"rc-file", ready_check_result:"Ready", source_system:"Manual Demo", sync_state:"Manual" },
  { ...base, person_id:"p-009", work_item_id:"w-closed", candidate_code:"DD-DEMO-009", candidate_name:"Kai Demo-Ridge", requirement_name:"External Training Request (Demo)", requirement_code:"EXT-TRAIN", pathway_type:"External Training Request", due_date:"2026-09-02", expiry_date:null, status:"Closed", next_action:"No action — closed", ready_check_id:"rc-closed", ready_check_result:"Ready", department_name:"Projects", role_name:"Telehandler Operator", availability_state:"Available" },
  { ...base, person_id:"p-011", work_item_id:"w-nrt", candidate_code:"DD-DEMO-011", candidate_name:"Avery Demo-Stone", requirement_name:"Mobile Plant NRT Pathway (Demo)", requirement_code:"NRT-PLANT", pathway_type:"NRT", due_date:"2026-09-03", expiry_date:null, status:"In Progress", next_action:"Complete NRT administration and record the human outcome explicitly", ready_check_id:"rc-nrt", ready_check_result:"Ready" },
  { ...base, person_id:"p-012", work_item_id:"w-voc", candidate_code:"DD-DEMO-012", candidate_name:"Blake Demo-Stone", requirement_name:"Loader VOC (Demo)", requirement_code:"VOC-LOAD", pathway_type:"VOC", due_date:"2026-09-03", expiry_date:"2027-03-24", status:"In Progress", next_action:"Complete evidence/signatures and record the assessor outcome", ready_check_id:"rc-voc", ready_check_result:"Ready" },
  { ...base, person_id:"p-013", work_item_id:"w-field", candidate_code:"DD-DEMO-013", candidate_name:"Casey Demo-Stone", requirement_name:"Field Interaction (Demo)", requirement_code:"FIELD-INT", pathway_type:"Field Interaction", due_date:"2026-09-04", expiry_date:null, status:"In Progress", next_action:"Complete field interaction and participant signature", ready_check_id:"rc-field", ready_check_result:"Ready" },
  { ...base, person_id:"p-014", work_item_id:"w-external", candidate_code:"DD-DEMO-014", candidate_name:"Devon Demo-Stone", requirement_name:"External Training Request (Demo)", requirement_code:"EXT-TRAIN", pathway_type:"External Training Request", due_date:"2026-09-05", expiry_date:null, status:"In Progress", next_action:"Progress provider booking and evidence processing", ready_check_id:"rc-external", ready_check_result:"Ready" },
];

const controls = [
  "Online learning complete",
  "Company induction complete",
  "Site/client induction complete",
  "SOP/procedure requirements complete",
  "Prerequisite training held",
  "Prerequisite VOC held where required",
  "Required licence/ticket held",
  "Required approval present",
  "Support/LLN note recorded where required",
];

function makeItems(workItemId, mode="ready") {
  return controls.map((control_name, index) => {
    const failed = mode === "blocked" && [2,4,6].includes(index);
    const stale = mode === "query" && index === 0;
    const reasons = ["Site induction is missing or expired.","Prerequisite training evidence is not current.","Licence/ticket evidence has not been verified."];
    const actions = ["Complete or verify the site induction.","Locate current prerequisite evidence or complete the prerequisite.","Verify approved licence/ticket evidence."];
    const failIndex = [2,4,6].indexOf(index);
    return {
      ready_check_id:`rc-${workItemId}`, work_item_id:workItemId,
      ready_check_item_id:`${workItemId}-${index+1}`, sort_order:index+1, control_name,
      is_required:index !== 5 || workItemId.includes("ready"), is_met:failed ? false : true,
      reason:failed ? reasons[failIndex] : stale ? "Online-learning source is stale and requires verification." : null,
      next_action:failed ? actions[failIndex] : stale ? "Refresh or manually verify the authoritative LMS record." : null,
      source_system:index===0 ? "LMS One (Mock)" : index===7 ? "Microsoft 365 (Mock)" : index===3 || index===8 ? "Manual Demo" : "STEMS One (Mock)",
      source_timestamp:stale ? "2026-08-23T08:00:00+08:00" : "2026-08-26T07:30:00+08:00",
      last_sync_at:stale ? "2026-08-23T08:00:00+08:00" : "2026-08-26T07:30:00+08:00",
      sync_state:stale ? "Stale" : (index===3 || index===8 ? "Manual" : "Current"),
    };
  });
}

export const mockReadyChecks = Object.fromEntries(mockRows.map((row) => [row.work_item_id, makeItems(row.work_item_id, row.status === "Blocked" ? "blocked" : row.status === "Query" ? "query" : "ready")]));
