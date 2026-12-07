<p align="center"><img src="assets/logo.png" width="120" alt="NHS ERP logo"></p>

# NHS ERP

A Flutter + Supabase ERP application for **product management, inventory, point of sale (POS) and sales reporting**. It targets **Android** and **Web** with one responsive Material 3 interface.

---

## Contents

1. [Features](#features)
2. [Technology Stack](#technology-stack)
3. [Requirements](#requirements)
4. [Setup](#setup)
5. [Run and Build](#run-and-build)
6. [User Roles](#user-roles)
7. [How to Use](#how-to-use)
8. [Database](#database)
9. [Project Structure](#project-structure)
10. [Testing](#testing)
11. [Troubleshooting](#troubleshooting)
12. [Known Limitations](#known-limitations)

---

## Features

| Module | What it does |
|---|---|
| **Authentication** | Email/password signup, login and logout with Supabase Auth |
| **Dashboard** | Total products, total stock, low/out-of-stock counts, today's and total sales, 7-day sales chart, best sellers, recent transactions, low stock alerts. Refreshes on database changes |
| **Products** | Add, view, edit and soft-delete; categories; image upload; search, filter and sort; active/inactive status |
| **Inventory** | Stock In, Stock Out, Stock Adjustment, low/out-of-stock lists, full movement history (overall and per product) |
| **POS** | Product search and barcode/SKU entry, cart, discount, tax, Cash/Card/Mobile Banking/Other, change calculation |
| **Sales** | Invoice history, search by invoice number or customer, date filter, invoice details |
| **Receipts** | 80 mm PDF receipt, print or download |
| **Users** (admin) | List all users, create accounts, change roles, edit names |

## Technology Stack

- **Frontend:** Flutter (Dart), Material 3
- **Backend:** Supabase (Auth, PostgreSQL, Storage, Realtime)
- **State management:** `provider`
- **Packages:** `supabase_flutter`, `pdf`, `printing`, `image_picker`, `intl`

## Requirements

- Flutter SDK (developed with Flutter 3.50.0 stable, Dart SDK `^3.14.0`)
- Android Studio with the Android SDK (for Android builds)
- Google Chrome (for web)
- A [Supabase](https://supabase.com) project

Check your environment:

```bash
flutter doctor
```

## Setup

### 1. Get the dependencies

```bash
flutter pub get
```

### 2. Configure Supabase

Edit [lib/core/supabase_config.dart](lib/core/supabase_config.dart):

```dart
const supabaseUrl = 'https://YOUR-PROJECT.supabase.co';
const supabaseAnonKey = 'YOUR-PUBLISHABLE-KEY';
```

You can find both in the Supabase dashboard under **Project Settings → API**. Skip this step if you are using the project's existing Supabase backend.

> **Never** put the `service_role` or any secret key in the app.

### 3. Create the database

In the Supabase dashboard, open **SQL Editor** and run these files **in order**:

1. [supabase/migrations/001_erp_core.sql](supabase/migrations/001_erp_core.sql): tables, security policies, functions and the image storage bucket
2. [supabase/migrations/002_user_management.sql](supabase/migrations/002_user_management.sql): user role management

Both scripts are safe to run more than once.

### 4. Email confirmation (optional)

If **Confirm email** is enabled (Authentication → Providers → Email), new users must verify their email before they can log in. Turn it off if admins should be able to create accounts that work immediately.

### 5. Create the first admin

- On an empty project, the **first person to sign up** becomes admin.
- If users already exist when the first migration runs, the **earliest** account becomes admin.
- Everyone after that is staff.

To make a specific account admin manually:

```sql
update public.profiles set role = 'admin' where email = 'you@example.com';
```

## Run and Build

```bash
# Run on a connected Android phone or emulator
flutter run

# Run in the browser
flutter run -d chrome

# Build a release APK
flutter build apk --release

# Build for web hosting
flutter build web
```

| Output | Location |
|---|---|
| APK | `build/app/outputs/flutter-apk/app-release.apk` |
| Web | `build/web/` |

**Before publishing to Google Play:** the app still uses the default application ID `com.example.nhs_erp` and signs release builds with the debug key. Change the ID and configure a release keystore in `android/app/build.gradle.kts`.

### Regenerate the logo

On Windows, from the project root:

```bash
powershell -ExecutionPolicy Bypass -File tool/make_logo.ps1
```

This rewrites the in-app logo, Android launcher icons and web icons.

## User Roles

| Action | Admin | Staff |
|---|:---:|:---:|
| View dashboard, products, inventory and sales | ✅ | ✅ |
| Make sales in POS and print receipts | ✅ | ✅ |
| Add, edit and delete products and categories | ✅ | ❌ |
| Stock In / Out / Adjustment | ✅ | ❌ |
| Manage users | ✅ | ❌ |
| Change business settings | ✅ | ❌ |

These rules are enforced in the database (Row Level Security and functions), not only hidden in the interface.

## How to Use

1. **Categories:** Products → *Categories* → add your categories.
2. **Products:** Products → *Add Product*. Name, SKU and selling price are required.
3. **Stock:** Inventory → use **+** (Stock In), **−** (Stock Out) or **Adjust**. Adjustments need a reason.
4. **Sell:** POS → tap products (or type/scan a barcode and press Enter) → set discount and payment method → *Complete Sale*.
5. **Receipt:** print or download from the success window, or later from **Sales**.
6. **Staff accounts:** Users → *Add User*.

### Tax, currency and business name

These are stored in the `settings` table. There is no settings screen yet, so change them in the SQL Editor:

```sql
update public.settings
set tax_rate = 5, currency_symbol = '৳', business_name = 'NHS ERP'
where id = 1;
```

Tax defaults to 0 and is applied to *subtotal − discount*. Log in again to load the new values.

## Database

| Table | Purpose |
|---|---|
| `profiles` | User name, email and role |
| `settings` | Business name, currency symbol, tax rate |
| `categories` | Product categories |
| `products` | Product catalog and current stock |
| `stock_movements` | History of every stock change |
| `sales` | Invoices |
| `sale_items` | Products in each invoice |
| `payments` | Payment method, amount received, change |

| Function | Purpose |
|---|---|
| `complete_sale` | Saves sale, items, payment and stock deduction in one transaction |
| `adjust_stock` | Stock In / Out / Adjustment with history |
| `dashboard_summary` | All dashboard figures in one request |
| `set_user_role`, `set_user_name` | Admin-only user management |

Important rules:

- Stock cannot be changed by a direct table update, only through the functions, so every change is recorded.
- Sale prices are read from the database, not sent by the app.
- A repeated checkout request does not create a duplicate sale.
- Deleting a product is a soft delete, so past invoices stay intact.

## Project Structure

```text
nhs_erp/
├── android/                 Android project
├── web/                     Web files and icons
├── assets/                  Logo
├── lib/
│   ├── main.dart            App entry point
│   ├── core/                Theme colors, formatting, helpers, Supabase config
│   ├── models/              Data models
│   ├── repositories/        Supabase queries
│   ├── providers/           State management
│   ├── services/            PDF receipt
│   ├── widgets/             Shared widgets
│   └── screens/
│       ├── login_screen.dart
│       ├── app_shell.dart   Navigation (sidebar, rail, drawer)
│       ├── dashboard_screen.dart
│       ├── products/
│       ├── inventory/
│       ├── pos/
│       ├── sales/
│       └── users/
├── supabase/migrations/     SQL scripts
├── test/                    Tests
└── tool/                    Logo generator
```

## Testing

```bash
flutter analyze
flutter test
```

The tests cover POS cart rules: totals, stock limits, cash validation and discount cap. They do not cover the screens or the database functions.

`flutter analyze` currently reports informational notices only, mainly that `package:flutter/material.dart` is deprecated in favour of `material_ui`.

## Troubleshooting

| Problem | Solution |
|---|---|
| `Failed host lookup` on a phone | Check the internet connection, VPN or Private DNS, and that the Supabase project is not paused. The `INTERNET` permission must stay in `android/app/src/main/AndroidManifest.xml` |
| "Database tables are missing" | Run the SQL migrations |
| "You do not have permission" | The action needs an admin account |
| New user cannot log in | Verify the email, or disable *Confirm email* |
| Product images do not upload | Check that the `product-images` storage bucket exists and you are an admin |
| Old icon still showing | Uninstall the old app, then install the new APK |

## Known Limitations

- No refunds or sale cancellation.
- No user deletion, deactivation or password reset inside the app.
- No camera barcode scanner (USB/keyboard scanners work).
- No settings screen.
- PDF receipts show `Tk` instead of `৳`, and non-Latin text such as Bangla names may not print, because of the default PDF font.
- The product list loads the whole catalog, which suits small and medium inventories.
