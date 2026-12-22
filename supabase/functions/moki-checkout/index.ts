Deno.serve(async (req) => {
 const headers = {"Content-Type":"application/json","Cache-Control":"no-store"};
 const reply=(status:number,data:unknown)=>new Response(JSON.stringify(data),{status,headers});
 if(req.method!=="POST")return reply(405,{error:"Method not allowed"});
 const key=Deno.env.get("STRIPE_SECRET_KEY");
 if(!key?.startsWith("sk_test_"))return reply(503,{error:"Test payments not configured"});
 const auth=req.headers.get("Authorization");
 if(!auth?.startsWith("Bearer "))return reply(401,{error:"Sign in required"});
 const base=Deno.env.get("SUPABASE_URL"), anon=Deno.env.get("SUPABASE_ANON_KEY");
 if(!base||!anon)return reply(503,{error:"Auth unavailable"});
 try {
 const account=await fetch(base+"/auth/v1/user",{headers:{Authorization:auth,apikey:anon}});
 if(!account.ok)return reply(401,{error:"Invalid session"});
 const user=await account.json();
 const origin=Deno.env.get("MOKI_PAYMENT_RETURN_URL");
 if(!origin||!origin.startsWith("https://"))return reply(503,{error:"Return URL not configured"});
 const returnUrl=new URL(origin);
 if(returnUrl.protocol!=="https:"||returnUrl.username||returnUrl.password)return reply(503,{error:"Invalid return URL"});
 returnUrl.searchParams.set("moki_checkout","success");
 returnUrl.searchParams.delete("session_id");
 returnUrl.hash="";
 const successUrl=returnUrl.toString()+(returnUrl.search?"&":"?")+"session_id={CHECKOUT_SESSION_ID}";
 returnUrl.searchParams.set("moki_checkout","cancel");
 const body=new URLSearchParams({"mode":"payment","line_items[0][price_data][currency]":"myr","line_items[0][price_data][product_data][name]":"Moki Promote (test only)","line_items[0][price_data][unit_amount]":"500","line_items[0][quantity]":"1","client_reference_id":user.id,"metadata[user_id]":user.id,"metadata[product]":"promote_test","success_url":successUrl,"cancel_url":returnUrl.toString()});
 const result=await fetch("https://api.stripe.com/v1/checkout/sessions",{method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/x-www-form-urlencoded"},body});
 if(!result.ok)return reply(502,{error:"Checkout unavailable"});
 const session=await result.json();
 if(typeof session.url!=="string"||!session.url.startsWith("https://checkout.stripe.com/")||typeof session.id!=="string"||!session.id.startsWith("cs_test_"))return reply(502,{error:"Invalid checkout response"});
 return reply(200,{url:session.url,session_id:session.id,test:true});
 }catch{return reply(502,{error:"Checkout unavailable"});}
});