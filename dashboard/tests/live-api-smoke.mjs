import assert from "node:assert/strict";
const API="https://qalqydxztrmujbzixulr.supabase.co/functions/v1/dustin-diesel-demo-api";
async function post(body,token=""){const response=await fetch(API,{method:"POST",headers:{"Content-Type":"application/json",...(token?{Authorization:`Bearer ${token}`}:{})},body:JSON.stringify(body)});const data=await response.json();if(!response.ok)throw new Error(data.error||`HTTP ${response.status}`);return data;}
const login=await post({action:"login",username:"mak",pin:"2468"});assert.ok(login.token);assert.equal(login.user.name,"Mak");
const queue=await post({action:"queue"},login.token);assert.equal(queue.rows.length,54);assert.ok(queue.rows.every((row)=>row.next_action));
const target=queue.rows.find((row)=>row.ready_check_id);assert.ok(target);
const ready=await post({action:"ready_check",work_item_id:target.work_item_id},login.token);assert.equal(ready.items.length,9);
console.log("PASS live API smoke: login, 54 queue rows, 9-item Ready Check");
