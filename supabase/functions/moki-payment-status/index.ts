Deno.serve(async (req) => {
 const reply=(status:number,data:unknown)=>new Response(JSON.stringify(data),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
 if(req.method!=="POST")return reply(405,{error:"Method not allowed"});
 const key=Deno.env.get("STRIPE_SECRET_KEY");
 const base=Deno.env.get("SUPABASE_URL"),anon=Deno.env.get("SUPABASE_ANON_KEY");
 if(!key?.startsWith("sk_test_")||!base||!anon)return reply(503,{error:"Test payments not configured"});
 const auth=req.headers.get("Authorization");
 if(!auth?.startsWith("Bearer "))return reply(401,{error:"Sign in required"});
 try {
 const account=await fetch(base+"/auth/v1/user",{headers:{Authorization:auth,apikey:anon}});
 if(!account.ok)return reply(401,{error:"Invalid session"});
 const user=await account.json();
 const input=await req.json();
 const id=input?.session_id;
 if(typeof id!=="string"||!/^cs_test_[A-Za-z0-9_]{1,200}$/.test(id))return reply(400,{error:"Invalid test session"});
 const result=await fetch("https://api.stripe.com/v1/checkout/sessions/"+encodeURIComponent(id),{headers:{Authorization:"Bearer "+key}});
 if(!result.ok)return reply(404,{error:"Session unavailable"});
 const session=await result.json();
 if(session.client_reference_id!==user.id||session.metadata?.user_id!==user.id||session.metadata?.product!=="promote_test"||session.livemode!==false||session.currency!=="myr"||session.amount_total!==500)return reply(404,{error:"Session unavailable"});
 const paid=session.status==="complete"&&session.payment_status==="paid";
 if(paid){
 const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 if(!service)return reply(503,{error:"Test ledger not configured"});
 const saved=await fetch(base+"/rest/v1/moki_test_payments?on_conflict=session_id",{
 method:"POST",headers:{apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json",Prefer:"resolution=ignore-duplicates,return=minimal"},
 body:JSON.stringify({session_id:id,user_id:user.id,product:"promote_test",amount_minor:500,currency:"myr"})
 });
 if(!saved.ok)return reply(503,{error:"Payment verified but ledger unavailable; retry verification"});
 }
 return reply(200,{test:true,paid,recorded:paid,amount_minor:500,currency:"myr",status:session.status});
 }catch{return reply(502,{error:"Verification unavailable"});}
});