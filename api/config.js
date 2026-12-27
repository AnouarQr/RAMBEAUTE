/* Public values the owner's page needs to sign in. The secret key is never sent. */
const{URL_,ready}=require('./_lib');
module.exports=(req,res)=>{res.setHeader('Cache-Control','no-store');if(!ready())return res.status(503).json({error:'not_configured'});res.status(200).json({url:URL_(),key:process.env.SUPABASE_PUBLISHABLE_KEY})};
