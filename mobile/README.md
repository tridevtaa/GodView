# Godview app (Flutter)

The Android and iOS app, rebuilt in Flutter. It reads the same Supabase
database as the web app (`../frontend`), with the same access rules.

So far: Google sign-in, Home, Students (search, class filter), a student's
profile (call or WhatsApp a parent, fees, details), Fees (totals, today's
payments, who owes, a student's dues and payments, collect a fee),
Academics (attendance: the register for class teachers, every class's
numbers for leads; homework: teachers give it to a class or some students,
leads read it; results: entering marks, or every class's results read only
for the principal and academic head), Messages (parent conversations,
approving leave and certificate requests, owners and admins message many
parents at once), Notices (from Home: read, post with a date, picture or the
letterhead, pin, remove) and Account (from Home: switch school, sign out). Tabs follow App access, as on the web. Goddess comes
later.

## Run

```
cp env.example.json env.json   # Supabase URL and publishable key
flutter run --dart-define-from-file=env.json
```

Debug builds install as `in.godview.app.dev` (on Android, named "Godview
dev"), next to the store app. Release builds use `in.godview.app`. With more
than one device connected, pick one: `flutter devices`, then `-d <id>`.

Google sign-in returns to `in.godview.app://login-callback`, which must be in
Supabase's allowed redirect URLs.

## Look at the screens without signing in

```
flutter test --update-goldens --dart-define=PREVIEW=true test/preview_test.dart
```

Writes `test/goldens/*.png` from sample students.
