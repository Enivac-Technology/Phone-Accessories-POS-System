<div align="center">

<img src="assets/images/app_icon.png" alt="Phone Accessories POS System Logo" width="96" height="96" />

# 📱 Phone Accessories POS & Repair Management System

**A modern, cross-platform Point of Sale, Inventory, Customer CRM, and Mobile Repair Service platform built with Flutter & Firebase.**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.14+-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Hosting-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)](https://firebase.google.com)
[![Platforms](https://img.shields.io/badge/Platforms-Web%20%7C%20Windows%20%7C%20Android%20%7C%20iOS-6366F1?style=for-the-badge)](#)
[![Live Demo](https://img.shields.io/badge/Live%20Demo-Firebase%20Hosting-10B981?style=for-the-badge&logo=googlechrome&logoColor=white)](https://phone-accessories-71565.web.app)

[🚀 Live Demo](https://phone-accessories-71565.web.app) •
[✨ Features](#-key-features) •
[🎭 Roles](#-explore-by-role) •
[🏗️ Architecture](#️-architecture--data-model) •
[⚡ Quick Start](#-quick-start) •
[🔐 Security](#-security)

</div>

---

## 🌟 Overview

**Phone Accessories POS System** by [**Enivac Technology**](https://github.com/Enivac-Technology) is an end-to-end retail and service shop management application designed for mobile accessory stores and phone repair centers. It unifies fast POS billing, barcode label printing, batch-tracked inventory, sales returns, cash drawer triggering, customer history, and repair job tracking in one real-time Firebase-backed workspace.

> **🌐 Try the Hosted Web App:** [https://phone-accessories-71565.web.app](https://phone-accessories-71565.web.app)

---

## ✨ Key Features

| Module | Capabilities |
| :--- | :--- |
| 🛒 **Point of Sale (POS)** | Fast product search & SKU/barcode lookup, item & bill discounts, warranty tracking, Cash / Card / Bank Transfer payments, automatic change calculation, and transactional stock deduction. |
| ↩️ **Sales Returns & Refunds** | Partial or full invoice returns with condition tracking (`Good (Restock)`, `Damaged`, `Expired`) — automatically restocking only good-condition items. |
| 🖨️ **Receipts, Barcodes & Cash Drawer** | Thermal receipt printing (`58 mm` & `80 mm`), customizable shop header, barcode sticker (`50×30 mm`) & A4 grid label printing, plus Windows ESC/POS cash drawer kick support. |
| 📦 **Inventory & Stock Batches** | Categorized catalog (`Cases & Covers`, `Tempered Glass`, `Chargers`, `Cables`, `Audio`, `Power Banks`, `Smart Watches`, `Spare Parts`), low-stock alerts, cost/selling margin tracking, and batch-level restock history. |
| 🔧 **Repair & Service Desk** | End-to-end repair tickets (`Pending` → `Diagnosing` → `In Repair` → `Ready for Pickup` → `Delivered & Paid`), IMEI/serial tracking, advance payments, technician notes, and automatic `60% / 40%` service/admin profit split reports. |
| 👥 **Customer Management (CRM)** | Phone-number-normalized customer profiles with automatic purchase count, total spend, repair count, and visit history. |
| 📊 **Analytics & Reports** | Real-time KPI cards, 7-day revenue charts, POS bill history, service profit breakdowns, and staff performance tracking. |
| 🧪 **Built-in Demo Data Seeder** | One-click **Load Demo Data** and **Clear Demo Data** controls inside **Admin → Settings** for instant testing or client presentations. |

---

## 🎭 Explore by Role

Click any role below to expand its workspace capabilities:

<details>
<summary><strong>👑 Admin Workspace</strong> — Full store control, analytics, staff & settings</summary>

- **Overview Dashboard:** Live revenue trends, sales & repair KPIs, and low-stock warnings.
- **Inventory & Batches:** Create/edit products, manage discounts & warranties, record supplier restock batches, and print barcode labels.
- **POS Bills & Service Dashboards:** Inspect all invoices, process returns, and monitor repair job profitability.
- **Reports & Analytics:** Financial summaries, profit splits, and return impact tracking.
- **Customers & Staff:** Manage customer profiles and create `Admin`, `Cashier`, or `Service` staff accounts without signing yourself out.
- **Settings:** Configure thermal bill headers, paper width (`58mm` / `80mm`), barcode label layout, POS cash drawer printer, and Demo Data seeding.

</details>

<details>
<summary><strong>🧾 Cashier / POS Workspace</strong> — Fast checkout, bills & drop-off intake</summary>

- **POS Terminal:** Quick cart checkout with real-time stock validation and customer lookup by phone.
- **Bills & History:** View recent invoices, reprint thermal receipts, and process customer returns.
- **Repair Intake:** Log incoming repair tickets and record advance payments at the front counter.

</details>

<details>
<summary><strong>🔧 Service & Repair Workspace</strong> — Technician workflow & service reports</summary>

- **Service Dashboard:** Track active tickets across `Pending`, `Diagnosing`, `In Repair`, and `Ready for Pickup`.
- **Service POS:** Update technician notes, finalize repair costs, mark jobs delivered & paid, and print service receipts.
- **Service Reports:** View completed repair revenue and technician/admin profit shares (`60%` / `40%`).

</details>

---

## 🏗️ Architecture & Data Model

```mermaid
flowchart LR
    UI["Flutter App\n(Web · Windows · Android · iOS)"]
    Provider["Provider State\n(Auth · Cart · Settings)"]
    Auth["Firebase Auth\n(Email / Password)"]
    DB["Cloud Firestore\n(Real-Time Database)"]
    Print["Printing & Hardware\n(PDF · Barcodes · Cash Drawer)"]

    UI --> Provider
    Provider --> Auth
    Provider --> DB
    UI --> Print
```

<details>
<summary><strong>📂 Click to view Cloud Firestore Collections</strong></summary>

| Collection | Purpose |
| :--- | :--- |
| `users/{uid}` | Staff profile (`name`, `email`, `role`: `admin` \| `cashier` \| `service`, `isActive`, `createdAt`) |
| `products/{productId}` | Catalog items (`name`, `sku`, `category`, `brand`, `price`, `costPrice`, `discount`, `stockQty`, `lowStockThreshold`) |
| `products/{productId}/batches/{batchId}` | Stock restock batches (`batchNo`, `quantity`, `costPrice`, `sellingPrice`, `supplier`, `receivedAt`) |
| `sales/{saleId}` | POS invoices (`invoiceNo`, `items[]`, `subtotal`, `discount`, `total`, `paymentMethod`, `returns[]`, `createdAt`) |
| `repair_jobs/{jobId}` | Repair tickets (`ticketNo`, `deviceBrand`, `deviceModel`, `imeiOrSerial`, `status`, `estimatedCost`, `finalCost`, `isPaid`) |
| `customers/{normalizedPhone}` | Unique customer records (`name`, `phone`, `totalPurchases`, `totalSpent`, `totalRepairs`, `lastVisitAt`) |

</details>

---

## ⚡ Quick Start

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`Dart ^3.14.0`)
- [Firebase CLI](https://firebase.google.com/docs/cli) (`npm install -g firebase-tools`)
- [FlutterFire CLI](https://firebase.flutter.dev/docs/cli/) (`dart pub global activate flutterfire_cli`)

### 1. Clone & Install
```bash
git clone https://github.com/Enivac-Technology/Phone-Accessories-POS-System.git
cd Phone-Accessories-POS-System
flutter pub get
```

### 2. Configure Firebase
```bash
firebase login
flutterfire configure
```
> Until you run `flutterfire configure`, the app launches into a built-in **Firebase Setup Screen** guiding you through connecting your project.

### 3. Deploy Firestore Security Rules
```bash
firebase deploy --only firestore:rules
```

<details>
<summary><strong>4. Create Your First Admin Account</strong></summary>

1. In the **Firebase Console**, go to **Authentication → Sign-in method** and enable **Email/Password**.
2. Go to **Authentication → Users → Add user**, create your admin account, and copy the **User UID**.
3. Go to **Firestore Database → Data → Start collection** (`users`) and add a document whose **Document ID** is that exact **User UID**:
   ```json
   {
     "name": "Admin",
     "email": "admin@yourshop.com",
     "role": "admin",
     "isActive": true,
     "createdAt": "<Current Timestamp>"
   }
   ```

</details>

<details>
<summary><strong>5. Run Locally or Deploy to Firebase Hosting</strong></summary>

**Run locally:**
```bash
flutter run -d chrome    # Web
flutter run -d windows   # Windows Desktop
flutter run              # Connected Android / iOS device
```

**Build & Deploy to Firebase Hosting:**
```bash
flutter build web --release
firebase deploy --only hosting
```

**Load Sample Data:**
Sign in as **Admin**, open **Settings → Demo Data**, and click **Load Demo Data** to populate 12 products, 6 customers, 8 sales, and 6 repair jobs in one click.

</details>

---

## 🔐 Security

Security rules in [`firestore.rules`](firestore.rules) enforce strict Role-Based Access Control (RBAC) server-side:

- **Admin-Only User Provisioning:** Only active admins can create, update, or delete documents in `users/{uid}`, preventing self-signup privilege escalation.
- **Scoped Cashier Writes:** Active staff can decrement `stockQty`/`updatedAt` during checkout and append `returns` to `sales`, while product pricing, deletion, and stock batches remain Admin-only.
- **Clean Public Repository:** Local Firebase config files (`google-services.json`, `GoogleService-Info.plist`, `firebase.json`, `.firebaserc`, `.firebase/`) are excluded via [`.gitignore`](.gitignore), and [`lib/firebase_options.dart`](lib/firebase_options.dart) ships with safe placeholders.

---

## 📁 Project Structure

```text
lib/
├── core/
│   ├── theme/          # AppTheme & visual styling
│   └── utils/          # LKR currency/date formatters & confirmation dialogs
├── models/             # AppUser, Product, StockBatch, Sale, RepairJob, Customer
├── providers/          # AuthProvider, CartProvider, SettingsProvider
├── screens/
│   ├── admin/          # Overview, Inventory, POS Bills, Service Dashboard, Reports, Customers, Staff, Settings
│   ├── auth/           # LoginScreen & FirebaseSetupScreen
│   ├── cashier/        # POS Terminal, Bills, History, Repair Intake
│   └── service/        # Service Dashboard, Service POS, Service Reports
├── services/           # AuthService, FirestoreService, CashDrawerService, DemoDataService
└── widgets/            # ReceiptDialog, BarcodePrintDialog, SaleReturnDialog, RevenueChartCard
```

---

## 🏢 Maintainer

<div align="center">

Built and maintained by [**Enivac Technology**](https://github.com/Enivac-Technology)

If you find this project helpful, consider giving it a ⭐ on GitHub!

</div>
