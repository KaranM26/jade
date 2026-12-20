// ask-finly: OLD NAME, kept only so installed builds that still call /functions/v1/ask-finly keep working
// (Android, and iOS builds from before the ask-jade switch). It is the same code as ask-jade, not a copy.
// Remove this function once no installed build calls it (check the Edge Functions logs), then delete this folder.
// Deploy:  supabase functions deploy ask-finly   (after any change to ask-jade, deploy BOTH)
import "../ask-jade/index.ts";
