# SmartPark: Smart Parking Management System

One Flutter codebase, one Supabase backend, two apps:

| App | Entry point | Runs on |
|---|---|---|
| **User app** (find parking, book, QR ticket) | `lib/main.dart` | Android, iOS |
| **Admin dashboard** (slots, check-in/out, reports) | `lib/main_admin.dart` | Chrome / web, desktop, tablet |

> **Important:** this code was written without a Flutter/Dart SDK available, so it has **never been compiled, analysed or run**. Expect a few small compile errors on first build. Run `flutter pub get` then `flutter analyze` and fix what it reports (usually imports, a renamed parameter in a package, or a deprecation).

## 1. Supabase setup

1. Create a project at supabase.com.
2. **Authentication > Providers > Email**: turn **Confirm email OFF** (mobile-number login uses a generated address like `9876543210@smartpark.app`).
3. **SQL Editor**: run `supabase/schema.sql`, then `supabase/seed.sql` (5 sample Delhi-NCR parking locations with slots).
4. Create your first admin: Authentication > Users > *Add user* (email + password, auto confirm), then run the snippet at the bottom of `schema.sql`:
   ```sql
   insert into admins (id, full_name, email, role)
   select id, 'Super Admin', email, 'super_admin' from auth.users where email = 'admin@example.com';
   ```
   Roles: `super_admin` (everything), `manager` (one location, pricing, reports), `staff` (slots, bookings, check-in/out, walk-in).
5. Copy **Project URL** and **anon key** from Project Settings > API.

## 2. Run

```bash
flutter create . --platforms=android,ios,web   # generates platform folders (first time only)
flutter pub get

# user app
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...

# admin dashboard
flutter run -d chrome -t lib/main_admin.dart \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```

Without the two `--dart-define` values the app shows a setup screen.

### Platform permissions (add after `flutter create`)

**Android** `android/app/src/main/AndroidManifest.xml`, inside `<manifest>`:
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.CAMERA"/>
<queries>
  <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
  <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="upi"/></intent>
</queries>
```
Set `minSdkVersion 21` or higher in `android/app/build.gradle`.

**iOS** `ios/Runner/Info.plist`:
```xml
<key>NSLocationWhenInUseUsageDescription</key><string>Show parking near you</string>
<key>NSCameraUsageDescription</key><string>Scan parking QR tickets</string>
<key>NSPhotoLibraryUsageDescription</key><string>Choose a profile photo</string>
```

## 3. How it works

- **No double booking:** a Postgres exclusion constraint (`no_overlapping_bookings`) rejects overlapping bookings of one slot, and the booking function locks the slot row. Two people booking at once: one wins, the other gets a clear error.
- **Slot status is computed**, not stored: available / reserved / occupied / maintenance. Admins can only enable or disable a slot (maintenance).
- **Pricing** is calculated on the server (hourly with daily cap, peak multiplier in IST, tax). Overstay = extra hours after the grace period times the extra-hour rate.
- **QR ticket** holds `SP:<booking_code>:<token>`; the token is random and unguessable. Admin check-in scans it with the camera or accepts the booking ID / vehicle number.
- **Realtime:** the slot grid and dashboards refresh when anyone books, checks in or checks out.
- **Reports:** revenue by day/week/month/year, online vs walk-in, two- vs four-wheeler, by location, charts, and export to PDF, Excel and CSV.

## 4. UPI payments

Each parking location has an admin-set **UPI ID and payee name** (Admin > Locations).

- Choosing UPI on a booking shows a **UPI QR** (`upi://pay?pa=…&pn=…&am=…&cu=INR`) and a *Pay with UPI app* button on the ticket.
- A QR cannot prove a payment happened. UPI and cash bookings therefore stay **Payment pending** until staff press *Confirm payment* (check-in screen, booking details, walk-in result, or automatically at check-out).
- The app never asks for a UPI PIN, OTP or bank password and stores only the UPI ID and payee name.
- Locations without a UPI ID don't offer the UPI option.

The standalone **UPI QR Generator** website is a separate single file, `upi-qr-generator/index.html`. It saves the UPI ID and name in the browser, so each time you only type an amount.

## 5. What is simulated

- **OTP:** a random 6-digit code is shown on screen (no SMS provider).
- **Card and net banking:** marked paid immediately (no gateway). Plug in Razorpay or similar by changing the payment step in `booking_screen.dart` and the `create_booking` function.
- **Push notifications:** notifications are stored in the database and shown in-app. For reminders before expiry, schedule `select generate_reminders();` every few minutes with `pg_cron`, and add Firebase Cloud Messaging for real push.
- **Maps:** OpenStreetMap tiles via `flutter_map` (no API key needed).

## 6. Project layout

```
lib/
  main.dart, main_admin.dart, bootstrap.dart
  core/       theme, widgets, formatting, UPI helper
  data/       models, Supabase repository, Riverpod providers
  features/
    auth/     login, register, OTP, forgot password
    user/     map, details, booking, ticket (QR/PDF), my bookings, notifications, profile
    admin/    overview, slots, bookings, check-in, check-out, walk-in,
              locations, pricing, customers, reports
supabase/     schema.sql, seed.sql
test/         upi_test.dart
```

## 7. Tests

**Database tests** (plain Postgres 16, no Supabase needed; `supabase/tests/`): create an empty database, then run in order `00_supabase_stubs.sql`, `schema.sql`, `seed.sql`, `01_setup_users.sql`, `02_booking_flow.sql` with `psql`. They check double booking, overlap, payment confirmation, check-in/out, overstay billing and cancellation; read the printed results (`OK` / `ERR: ...`).

**Dart tests:**

```bash
flutter test
```
