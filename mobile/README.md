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

Debug builds install as `in.godview.app.dev`, next to the store app, with
the same name and icon (the Play app's, from `../frontend/android`). Release builds use `in.godview.app`. With more
than one device connected, pick one: `flutter devices`, then `-d <id>`.

Google sign-in returns to `in.godview.app://login-callback`, which must be in
Supabase's allowed redirect URLs.

## Look at the screens without signing in

```
flutter test --update-goldens --dart-define=PREVIEW=true test/preview_test.dart
```

Writes `test/goldens/*.png` from sample students.

## Staff check-in

Off until the owner turns it on (here or on the website). Staff (not the
owner) get a Check in / Check out card on Home; the phone sends where it is
and `staff_check` measures the distance, so the time and the distance come
from the database. Whoever can see Staff gets a "Staff today" card on Home
with today's list and each person's month. Staff Edit changes the settings;
owners and admins pin the school's location standing at school. Uses
`geolocator` (location only while the app is open).

## Planner and syllabus

Home has a "Coming up" card (the school calendar) and a "Next exam" card;
both open the Planner: Calendar, Datesheet and Timetable. Owners and admins
add and edit calendar entries (for parents and staff, or staff only).
Teachers add exams for their classes and class teachers set their class's
periods. The syllabus is under Academics, next to Homework: teachers post it
unit by unit and parents see it in their app. The database checks each of
these again.

## Adding and editing students

Owners and admins get "Add student" on Students and an edit button on a
student's profile. Adding goes in steps, as on the web: Student, Class (with
the next admission no. in the grade's series and photos of the Aadhaar card,
birth certificate and SLC), Family, then Bus. Editing adds a step for the
admission details, saves only what changed, and keeps the admission no.
Home addresses on the map are still set on the website.

## Parents

Parents log in with the mobile number the school has and a password (to
start with, the child's first name and birth year; they set their own on
the first login), as on godview.in/parent. `lib/parent/`: Home (the child,
today's attendance, fees, attendance this month, homework, the next exam,
what's coming up, notices), Fees (with receipts to share), Results,
Homework (with the syllabus) and Messages (the child's conversation, with
Leave and Certificate requests). From Home: the datesheet and timetable,
and the school calendar. The account menu has My profile (photo, details,
children, delete account). A parent with more than one child switches on
Home. Red counts come from `parent_unread`; opening a section marks it seen.

## Notifications

Android only for now. The app uses the Play app's Firebase project
(godview-25fed): `android/app/google-services.json` holds both
`in.godview.app` and the debug `in.godview.app.dev`. After sign-in it asks
for permission and saves the phone's token with `save_native_push_token`,
the same as the Play app, so `push-message` needs no change. Taps open the
conversation, the noticeboard or the section the link names. Signing out
drops the token. The iPhone needs the Apple push key and an iOS app in the
same Firebase project first.
