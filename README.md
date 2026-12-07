# NHS ERP

**NHS ERP – Enterprise Resource Planning Mobile Application**

## Project Overview
NHS ERP is an Android-based ERP application developed using Flutter and Dart. It uses Supabase as its backend service.

## Technology Stack
- Flutter
- Dart
- Supabase Authentication
- Supabase PostgreSQL
- Material Design 3

## Current Features
- User Registration
- Email and Password Login
- Supabase Authentication
- User Profile Information
- Admin Dashboard
- Demo Statistics and Recent Activities
- Logout

## Project Structure
```text
nhs_erp/
├── android/
├── lib/
│   ├── main.dart
│   └── screens/
│       ├── login_screen.dart
│       └── dashboard_screen.dart
├── pubspec.yaml
└── README.md
```

## Run the Project

1. Install Flutter SDK.
2. Install Android Studio and Android SDK.
3. Open the project in VS Code.
4. Run:

```bash
flutter pub get
flutter run
```

## Build APK

```bash
flutter build apk --release
```

APK location:

`build/app/outputs/flutter-apk/app-release.apk`

## Backend Configuration
Backend: Supabase

The application uses Supabase URL and Publishable Key for initialization.

The recipient must configure their own credentials if they do not have access to the original Supabase project.

## Current Limitations
- Dashboard statistics are demo/static data.
- Employee, department and project management modules are not implemented yet.
- Admin-only authorization and database access policies require further configuration.

## Project Name
NHS ERP