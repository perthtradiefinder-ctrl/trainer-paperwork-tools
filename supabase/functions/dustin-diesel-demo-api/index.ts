import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS"};
const jsonHeaders={...corsHeaders,"Content-Type":"application/json"};
const encoder=new TextEncoder();const decoder=new TextDecoder();
const SUPABASE_URL=Deno.env.get("SUPABASE_URL")??"";const SERVICE_ROLE_KEY=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??"";
const supabase=createClient(SUPABASE_URL,SERVICE_ROLE_KEY,{auth:{persistSession:false,autoRefreshToken:false}});

function base64Url(bytes:Uint8Array){let binary="";for(const byte of bytes)binary+=String.fromCharCode(byte);return btoa(binary).replaceAll("+","-").replaceAll("/","_").replaceAll("=","");}
function fromBase64Url(value:string){const normalized=value.replaceAll("-","+").replaceAll("_","/");const pad="=".repeat((4-(normalized.length%4))%4);const binary=atob(normalized+pad);return Uint8Array.from(binary,(char)=>char.charCodeAt(0));}
async function hmac(value:string){const key=await crypto.subtle.importKey("raw",encoder.encode(SERVICE_ROLE_KEY),{name:"HMAC",hash:"SHA-256"},false,["sign"]);const signature=await crypto.subtle.sign("HMAC",key,encoder.encode(value));return base64Url(new Uint8Array(signature));}
async function createDemoToken(user:{id:string;display_name:string;app_role:string}){const payload={sub:user.id,name:user.display_name,role:user.app_role,exp:Math.floor(Date.now()/1000)+8*60*60,aud:"dustin-diesel-demo"};const encoded=base64Url(encoder.encode(JSON.stringify(payload)));return `${encoded}.${await hmac(encoded)}`;}
async function verifyDemoToken(req:Request):Promise<{id:string;name:string;role:string}|null>{const auth=req.headers.get("Authorization")??"";if(!auth.startsWith("Bearer "))return null;const [encoded,signature]=auth.slice(7).trim().split(".");if(!encoded||!signature)return null;const expected=await hmac(encoded);if(signature.length!==expected.length)return null;let mismatch=0;for(let i=0;i<signature.length;i+=1)mismatch|=signature.charCodeAt(i)^expected.charCodeAt(i);if(mismatch!==0)return null;try{const payload=JSON.parse(decoder.decode(fromBase64Url(encoded)));if(payload.aud!=="dustin-diesel-demo"||Number(payload.exp)<=Math.floor(Date.now()/1000))return null;return{id:String(payload.sub),name:String(payload.name),role:String(payload.role)};}catch{return null;}}
function respond(body:unknown,status=200){return new Response(JSON.stringify(body),{status,headers:jsonHeaders});}
function errorMessage(error:unknown){if(error&&typeof error==="object"&&"message" in error)return String((error as {message:unknown}).message);return "Unexpected demo API error";}
function required(body:Record<string,unknown>,key:string){const value=String(body[key]??"").trim();if(!value)throw new Error(`${key} is required`);return value;}
async function one(table:string,filters:Record<string,string>){let q=supabase.from(table).select("*");for(const [k,v] of Object.entries(filters))q=q.eq(k,v);const{data,error}=await q.maybeSingle();if(error)throw error;return data;}

Deno.serve(async(req:Request)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:corsHeaders});
 if(req.method!=="POST")return respond({error:"POST required"},405);
 if(!SUPABASE_URL||!SERVICE_ROLE_KEY)return respond({error:"Demo API is not configured"},503);
 let body:Record<string,unknown>;try{body=await req.json();}catch{return respond({error:"Invalid JSON body"},400);}const action=String(body.action??"");
 if(action==="login"){
  const username=String(body.username??"").trim().toLowerCase();const pin=String(body.pin??"").trim();if(username!=="mak"||pin!=="2468")return respond({error:"Invalid demo credentials"},401);
  const{data,error}=await supabase.from("app_users").select("id,display_name,app_role,fixture_key,is_active").eq("fixture_key","app-user:mak").eq("is_active",true).single();if(error||!data)return respond({error:"Mak demo identity is unavailable"},503);
  return respond({token:await createDemoToken(data),user:{id:data.id,name:data.display_name,role:data.app_role},demo:{site:"Perth Training",synthetic_only:true}});
 }
 const user=await verifyDemoToken(req);if(!user)return respond({error:"Demo session expired or invalid"},401);
 try{
  if(action==="meta"){
   const[{data:config,error:configError},{data:sync,error:syncError},{data:pathways,error:pathError}]=await Promise.all([
    supabase.from("app_configuration").select("config_key,config_value"),
    supabase.from("sync_events").select("event_type,completed_at,sync_state,error_message").order("started_at",{ascending:false}).limit(6),
    supabase.from("pathway_definitions").select("pathway_type,display_name,requires_human_outcome").order("display_name")
   ]);if(configError)throw configError;if(syncError)throw syncError;if(pathError)throw pathError;return respond({user,config,sync,pathways});
  }
  if(action==="queue"){const{data,error}=await supabase.from("v_work_queue_ui").select("*").order("due_date",{ascending:true,nullsFirst:false}).order("candidate_name",{ascending:true});if(error)throw error;return respond({user,rows:data??[]});}
  if(action==="ready_check"){
   const workItemId=required(body,"work_item_id");const{data,error}=await supabase.from("v_ready_check_detail").select("*").eq("work_item_id",workItemId).order("sort_order",{ascending:true});if(error)throw error;if(!data?.length)return respond({error:"Ready Check not found"},404);return respond({user,header:data[0],items:data});
  }
  if(action==="evaluate_ready_check"){
   const workItemId=required(body,"work_item_id");const{data,error}=await supabase.rpc("dd_evaluate_ready_check",{p_work_item_id:workItemId,p_actor_app_user_id:user.id});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="transition"){
   const workItemId=required(body,"work_item_id");const targetStatus=required(body,"target_status");const reason=body.reason==null?null:String(body.reason);const{data,error}=await supabase.rpc("dd_transition_work_item",{p_work_item_id:workItemId,p_target_status:targetStatus,p_actor_app_user_id:user.id,p_reason:reason});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="people"){
   const{data,error}=await supabase.from("v_people_profile_header").select("*").order("display_name");if(error)throw error;return respond({user,rows:data??[]});
  }
  if(action==="person_profile"){
   const personId=required(body,"person_id");const header=await one("v_people_profile_header",{person_id:personId});if(!header)return respond({error:"Person not found"},404);
   const[{data:reqs,error:reqErr},{data:pathways,error:pathErr},{data:permits,error:permitErr},{data:requests,error:trErr}]=await Promise.all([
    supabase.from("v_people_requirements").select("*").eq("person_id",personId).order("requirement_name"),
    supabase.from("v_pathway_runs_ui").select("*").eq("person_id",personId).order("due_date",{ascending:true,nullsFirst:false}),
    supabase.from("v_training_permit_summary").select("*").eq("person_id",personId).order("issue_date",{ascending:false}),
    supabase.from("training_requests").select("*").eq("person_id",personId).order("created_at",{ascending:false})
   ]);if(reqErr)throw reqErr;if(pathErr)throw pathErr;if(permitErr)throw permitErr;if(trErr)throw trErr;
   const workIds=(pathways??[]).map((x:any)=>x.work_item_id);const runIds=(pathways??[]).map((x:any)=>x.pathway_run_id);const permitIds=(permits??[]).map((x:any)=>x.id);
   const evidenceQ=workIds.length?supabase.from("evidence_items").select("*").in("work_item_id",workIds).order("created_at",{ascending:false}):Promise.resolve({data:[],error:null});
   const assessmentsQ=workIds.length?supabase.from("assessments").select("*").in("work_item_id",workIds).order("created_at",{ascending:false}):Promise.resolve({data:[],error:null});
   const actionsQ=runIds.length?supabase.from("development_actions").select("*").in("pathway_run_id",runIds).order("created_at",{ascending:false}):Promise.resolve({data:[],error:null});
   const entityIds=[...workIds,...runIds,...permitIds];const historyQ=entityIds.length?supabase.from("audit_events").select("*").in("entity_id",entityIds).order("occurred_at",{ascending:false}).limit(60):Promise.resolve({data:[],error:null});
   const [{data:evidence,error:eErr},{data:assessments,error:aErr},{data:actions,error:actErr},{data:history,error:hErr}]=await Promise.all([evidenceQ as any,assessmentsQ as any,actionsQ as any,historyQ as any]);if(eErr)throw eErr;if(aErr)throw aErr;if(actErr)throw actErr;if(hErr)throw hErr;
   return respond({user,header,requirements:reqs??[],pathways:pathways??[],permits:permits??[],training_requests:requests??[],evidence:evidence??[],assessments:assessments??[],actions:actions??[],history:history??[]});
  }
  if(action==="pathway_detail"){
   const workItemId=required(body,"work_item_id");const run=await one("v_pathway_runs_ui",{work_item_id:workItemId});if(!run)return respond({error:"Pathway not found"},404);const runId=String((run as any).pathway_run_id);
   const[{data:steps,error:sErr},{data:outcomes,error:oErr},{data:evidence,error:eErr},{data:assessments,error:aErr}]=await Promise.all([
    supabase.from("v_pathway_step_detail").select("*").eq("pathway_run_id",runId).order("sort_order"),
    supabase.from("v_human_outcomes_ui").select("*").eq("pathway_run_id",runId).order("recorded_at",{ascending:false}),
    supabase.from("evidence_items").select("*").eq("work_item_id",workItemId).order("created_at",{ascending:false}),
    supabase.from("assessments").select("*").eq("work_item_id",workItemId).maybeSingle()
   ]);if(sErr)throw sErr;if(oErr)throw oErr;if(eErr)throw eErr;if(aErr)throw aErr;
   let signatures:any[]=[];if(assessments?.id){const{data,error}=await supabase.from("assessment_signatures").select("*").eq("assessment_id",assessments.id).order("signer_role");if(error)throw error;signatures=data??[];}
   const pathwayType=String((run as any).pathway_type);let specialised:any={};
   if(pathwayType==="SME-supported VOC")specialised.sme=await one("sme_pathway_controls",{pathway_run_id:runId});
   if(pathwayType==="Operator Proficiency"){
    specialised.proficiency=await one("proficiency_reviews",{pathway_run_id:runId});const{data,error}=await supabase.from("development_actions").select("*").eq("pathway_run_id",runId).order("created_at",{ascending:false});if(error)throw error;specialised.development_actions=data??[];
   }
   if(pathwayType==="Field Interaction"){
    const{data,error}=await supabase.from("field_interactions").select("*").eq("pathway_run_id",runId).order("interaction_date",{ascending:false});if(error)throw error;specialised.field_interactions=data??[];const{data:counts,error:cErr}=await supabase.from("v_field_interaction_counts").select("*").eq("person_id",(run as any).person_id).order("period_key",{ascending:false});if(cErr)throw cErr;specialised.field_counts=counts??[];
   }
   if(pathwayType==="Training Permit"){
    specialised.permit=await one("v_training_permit_summary",{work_item_id:workItemId});if(specialised.permit?.id){const{data,error}=await supabase.from("permit_hours").select("*").eq("training_permit_id",specialised.permit.id).order("activity_date",{ascending:false});if(error)throw error;specialised.permit_hours=data??[];}
   }
   if(pathwayType==="External Training Request")specialised.training_request=await one("training_requests",{work_item_id:workItemId});
   return respond({user,run,steps:steps??[],outcomes:outcomes??[],evidence:evidence??[],assessment:assessments,signatures,specialised});
  }
  if(action==="complete_pathway_step"){
   const{data,error}=await supabase.rpc("dd_complete_pathway_step",{p_pathway_run_id:required(body,"pathway_run_id"),p_step_key:required(body,"step_key"),p_actor_app_user_id:user.id,p_notes:body.notes==null?null:String(body.notes),p_evidence_reference:body.evidence_reference==null?null:String(body.evidence_reference)});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="record_human_outcome"){
   const{data,error}=await supabase.rpc("dd_record_human_outcome",{p_pathway_run_id:required(body,"pathway_run_id"),p_actor_app_user_id:user.id,p_outcome:required(body,"outcome"),p_note:required(body,"note"),p_evidence_reference:body.evidence_reference==null?null:String(body.evidence_reference)});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="create_development_action"){
   const{data,error}=await supabase.rpc("dd_create_development_action",{p_pathway_run_id:required(body,"pathway_run_id"),p_actor_app_user_id:user.id,p_action_text:required(body,"action_text"),p_notes:body.notes==null?null:String(body.notes)});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="update_proficiency"){
   const{data,error}=await supabase.rpc("dd_update_proficiency_review",{p_pathway_run_id:required(body,"pathway_run_id"),p_actor_app_user_id:user.id,p_rating_summary:String(body.rating_summary??""),p_comments:String(body.comments??""),p_development_plan_required:Boolean(body.development_plan_required)});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="record_sme_control"){
   const{data,error}=await supabase.rpc("dd_record_sme_control",{p_pathway_run_id:required(body,"pathway_run_id"),p_actor_app_user_id:user.id,p_sme_display_name:String(body.sme_display_name??""),p_sme_role:String(body.sme_role??""),p_requirement_verified:Boolean(body.requirement_verified),p_evidence_reference:String(body.evidence_reference??""),p_sme_approval_state:String(body.sme_approval_state??"Pending"),p_management_approval_state:String(body.management_approval_state??"Pending")});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="complete_field_interaction"){
   const{data,error}=await supabase.rpc("dd_complete_field_interaction",{p_pathway_run_id:required(body,"pathway_run_id"),p_actor_app_user_id:user.id,p_interaction_date:required(body,"interaction_date"),p_evidence_reference:String(body.evidence_reference??""),p_participant_signature_reference:required(body,"participant_signature_reference"),p_comment:String(body.comment??"")});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="log_permit_hours"){
   const hours=Number(body.hours);if(!Number.isFinite(hours))return respond({error:"hours must be numeric"},400);const{data,error}=await supabase.rpc("dd_log_permit_hours",{p_training_permit_id:required(body,"training_permit_id"),p_actor_app_user_id:user.id,p_activity_date:required(body,"activity_date"),p_hours:hours,p_equipment_or_task:required(body,"equipment_or_task"),p_workplace_trainer_display:required(body,"workplace_trainer_display"),p_comment:String(body.comment??"")});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  if(action==="update_external_training"){
   const{data,error}=await supabase.rpc("dd_update_external_training_request",{p_training_request_id:required(body,"training_request_id"),p_actor_app_user_id:user.id,p_provider_name:String(body.provider_name??""),p_provider_status:required(body,"provider_status"),p_processing_state:required(body,"processing_state"),p_start_date:body.start_date?String(body.start_date):null,p_end_date:body.end_date?String(body.end_date):null,p_logistics_note:String(body.logistics_note??""),p_evidence_received:Boolean(body.evidence_received)});if(error)return respond({error:error.message},409);return respond({result:data});
  }
  return respond({error:"Unknown action"},404);
 }catch(error){console.error("dustin-diesel-demo-api",action,errorMessage(error));return respond({error:errorMessage(error)},500);}
});
