window.VybelyConfig = Object.freeze({
  url: "https://zjumkopeezwkodrvcvel.supabase.co",
  publishableKey: "sb_publishable_0_h82-4BUlWFqEj_0GIHvg_UrrxAV0-"
});

window.VybelySupabase = window.supabase.createClient(
  window.VybelyConfig.url,
  window.VybelyConfig.publishableKey,
  {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true
    }
  }
);
