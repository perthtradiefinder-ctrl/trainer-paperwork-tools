import test from "node:test";
import assert from "node:assert/strict";
import { filterQueue, dueBucket, freshnessLabel, readyItemState, canStart } from "../queue-utils.js";

const rows = [
  {candidate_name:"Avery Demo",candidate_code:"DD-DEMO-001",requirement_name:"Loader VOC",requirement_code:"VOC-LOAD",status:"Blocked",priority:"Critical",pathway_type:"VOC",department_name:"Operations",role_name:"Loader Operator",availability_state:"On Site",source_system:"STEMS One (Mock)",owner_name:"Mak",due_date:"2026-08-25",sync_state:"Current"},
  {candidate_name:"Blake Demo",candidate_code:"DD-DEMO-002",requirement_name:"Field Interaction",requirement_code:"FIELD-INT",status:"Ready",priority:"Normal",pathway_type:"Field Interaction",department_name:"Projects",role_name:"Telehandler Operator",availability_state:"Available",source_system:"Manual Demo",owner_name:"Mak",due_date:"2026-08-30",sync_state:"Manual",ready_check_result:"Ready",verification_required:false},
];
const now = new Date("2026-08-26T12:00:00+08:00");

test("search matches candidate and requirement",()=>{assert.equal(filterQueue(rows,{},"avery",now).length,1);assert.equal(filterQueue(rows,{},"field",now)[0].candidate_name,"Blake Demo");});
test("all required queue filters work",()=>{assert.equal(filterQueue(rows,{status:"Blocked"},"",now).length,1);assert.equal(filterQueue(rows,{priority:"Critical"},"",now).length,1);assert.equal(filterQueue(rows,{pathway:"Field Interaction"},"",now).length,1);assert.equal(filterQueue(rows,{department:"Projects"},"",now).length,1);assert.equal(filterQueue(rows,{role:"Loader Operator"},"",now).length,1);assert.equal(filterQueue(rows,{availability:"Available"},"",now).length,1);assert.equal(filterQueue(rows,{source:"Manual Demo"},"",now).length,1);assert.equal(filterQueue(rows,{owner:"Mak"},"",now).length,2);assert.equal(filterQueue(rows,{due:"Overdue"},"",now).length,1);assert.equal(filterQueue(rows,{due:"Next 7 days"},"",now).length,1);});
test("freshness and Ready Check states fail closed",()=>{assert.equal(freshnessLabel({sync_state:"Stale"}),"Verification Required");assert.equal(readyItemState({is_required:true,is_met:true,sync_state:"Failed"}),"Verification Required");assert.equal(readyItemState({is_required:true,is_met:false,sync_state:"Current"}),"Missing");assert.equal(readyItemState({is_required:true,is_met:true,sync_state:"Current"}),"Complete");});
test("Start requires Ready plus passed fresh Ready Check",()=>{assert.equal(canStart(rows[1]),true);assert.equal(canStart({...rows[1],status:"Blocked"}),false);assert.equal(canStart({...rows[1],verification_required:true}),false);});
test("due bucket uses operational windows",()=>{assert.equal(dueBucket(rows[0],now),"Overdue");assert.equal(dueBucket(rows[1],now),"Next 7 days");});
