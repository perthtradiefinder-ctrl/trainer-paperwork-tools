import assert from "node:assert/strict";
const API="https://qalqydxztrmujbzixulr.supabase.co/functions/v1/dustin-diesel-demo-api";
async function post(body,token=""){const response=await fetch(API,{method:"POST",headers:{"Content-Type":"application/json",...(token?{Authorization:`Bearer ${token}`}:{})},body:JSON.stringify(body)});const data=await response.json();if(!response.ok)throw new Error(data.error||`HTTP ${response.status}`);return data;}
const login=await post({action:"login",username:"mak",pin:"2468"});assert.ok(login.token);assert.equal(login.user.name,"Mak");
const queue=await post({action:"queue"},login.token);assert.equal(queue.rows.length,54);assert.ok(queue.rows.every((row)=>row.next_action));
const target=queue.rows.find((row)=>row.ready_check_id);assert.ok(target);
const ready=await post({action:"ready_check",work_item_id:target.work_item_id},login.token);assert.equal(ready.items.length,9);
const people=await post({action:"people"},login.token);assert.equal(people.rows.length,50);assert.ok(people.rows.every((p)=>p.candidate_code.startsWith("DD-DEMO-")));
const profile=await post({action:"person_profile",person_id:people.rows[0].person_id},login.token);assert.equal(profile.header.person_id,people.rows[0].person_id);assert.ok(Array.isArray(profile.requirements));assert.ok(Array.isArray(profile.pathways));
const meta=await post({action:"meta"},login.token);assert.equal(meta.pathways.length,7);
const types=new Set();for(const row of queue.rows){if(types.has(row.pathway_type))continue;const detail=await post({action:"pathway_detail",work_item_id:row.work_item_id},login.token);types.add(detail.run.pathway_type);assert.ok(detail.steps.length>0);assert.equal(detail.run.work_item_id,row.work_item_id);if(detail.run.requires_human_outcome)assert.ok(Array.isArray(detail.outcomes));if(detail.run.pathway_type==="Training Permit"){assert.ok(detail.specialised.permit);assert.ok(Array.isArray(detail.specialised.permit_hours));}}
assert.equal(types.size,7);
console.log("PASS live API smoke: login, 54 queue rows, Ready Check, 50 people, profiles and all 7 shared pathways");
