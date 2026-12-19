// Set at build time from env.json (see env.example.json):
//   flutter run --dart-define-from-file=env.json
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

// Where Google sends people back after signing in. Must be in Supabase's
// list of allowed redirect URLs (Authentication > URL Configuration).
const authRedirect = 'in.godview.app://login-callback';
