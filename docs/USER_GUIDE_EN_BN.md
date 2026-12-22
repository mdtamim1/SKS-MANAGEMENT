# SKS MANAGEMENT — Bilingual User & Operations Guide (English & বাংলা)

**Version:** 1.0 · **Currency:** Bangladeshi Taka (`৳` BDT, integer paisa precision) · **Business Timezone:** `Asia/Dhaka`

---

## Part 1 — English User Guide

### 1. Portals, Surface Rules & Device Lock
- **Android Mobile App** (`Owner`, `Manager`, `Staff`): Contains **only** operational and personal portals. Super Admin code is completely excluded from the APK.
- **Desktop Web App** (`Super Admin`, `Owner`, `Manager`, `Staff`): Full desktop grid workspace with `Ctrl+K` / `Cmd+K` quick command search, CSV/JSON exports, and the Web-only **Super Admin Control Center** (requires Authenticator **TOTP 2FA / AAL2**).
- **Phone Web Policy:** Opening the web URL on a mobile phone viewport (`< 600px`) or phone browser displays **"Use the Android App"**.
- **Single-Mobile + Single-Desktop Session Rule:** Each user ID can stay signed in on **1 Mobile + 1 Desktop** simultaneously. Logging into a second phone immediately displaces the first phone and wipes its local session.

### 2. Super Admin Setup & Governance (Web Only)
1. **First Super Admin Bootstrap:** Create the initial Auth user in Supabase Authentication, then run the SQL template in `supabase/seed.sql` to insert their `super_admin` row in `public.profiles`. On first Desktop Web login, scan the TOTP QR code using Google Authenticator or 1Password.
2. **User Directory:** Create `Owner`, `Manager`, and `Staff` accounts (`+ Create User`), reset passwords, or suspend accounts (suspension revokes all active mobile/desktop sessions immediately).
3. **Active Sessions Monitor:** Inspect every active mobile/desktop login and trigger **Force Logout** instantly.
4. **Governance & Thresholds:** Configure approval thresholds per module (default `৳10,000.00`), set Manager wallet limits and action permissions, define effective-dated Owner equity shares (must total `100.00% = 10,000 bps`), and lock/unlock closed monthly accounting periods.
5. **Backups:** Click **Export Backup** in the Control Center header to download a complete timestamped JSON snapshot of all ledger/control tables and Storage file inventories (audited in `audit_logs`).

### 3. Owner Portal Workflows
- **Overview:** Tactile 3D Wallet cards (tap to flip for account mask & negative rule), Partner Equity & Investment 3D cards (`Q + পাওনা / − দেনা`, `Account B`, `Net Position`), Receivable Aging (`Not Due`, `0–7d`, `8–30d`, `30d+`), and Attribution chips (`Hishab by • Edited by`).
- **Work Income (Jobs & Profit Allocation):**
  - Record contracted jobs (`R`), approved job expenses + team bills (`E`), client collections (`C`), and write-offs.
  - **Net Profit:** `P = R − E`. **Allocatable Profit:** `max(0, min(C, R) − E) − already_allocated`, additionally capped at **Company Free Cash** (wallet cash minus unpaid staff payables and undrawn owner obligations).
  - Allocate collected profit either to **Business Reserve** or **Owner Ledger (by Equity %)** using exact largest-remainder splitting.
- **Work Expenses & Partner Investment Splits:**
  - `Operating Expense`: Company P&L cost. If paid out-of-pocket by an Owner, the company owes reimbursement in `Account B`.
  - `Shared Investment`: Split across Owners by equity share (`Q_i = paid_i − share_i × X + settlements`). Check the **Partner Investment Split & Settlement** tab for suggested minimum partner-to-partner transfers that zero all `Q_i`.
- **Payroll, Advances & Owner Drawings:** Set effective-dated salary rates, run monthly payroll (supports February/leap-year calendar-day proration), issue advances, execute payouts (`cash = gross − advance_recovery`), and record Owner drawings.

### 4. Manager & Staff Portals
- **Manager Portal:** Manage site jobs, collections, operating expense vouchers (compressed EXIF-stripped photos uploaded to private Storage), team job bills, petty-cash wallet transfers, and payouts within configured limits. Managers **cannot** see `Shared Investments`, Owner equity shares, or company profit totals. Above-threshold entries enter `Pending Approval` for another Owner (or Super Admin if only one Owner exists) to approve.
- **Staff Portal:** Private personal ledger showing current salary rate, last salary payout (`gross`, `recovery`, `cash`, `date`, `channel`), total earned (`মোট আয়`), remaining advance (`বাকি অগ্রিম`), unpaid payable (`বকেয়া`), full timeline, and 1-tap **PDF Payslip** download/share.

### 5. Password-Gated Financial Edits & Period Locks
- Editing or voiding any financial record requires clicking **Edit**, reviewing the before/after diff, re-entering your **account password**, and entering a **reason (min 10 characters)**.
- Every financial edit writes an immutable `before_json` / `after_json` diff to `audit_logs` and posts reversal/replacement ledger rows.
- **Lockout Rule:** 5 failed password attempts within 15 minutes locks financial edits for **15 minutes** and triggers a security alert to Owners & Super Admin.
- Locked months reject backdated edits or offline syncs; corrections must be posted as Adjustments/Reversals in an open month.

---

## ২য় অংশ — বাংলা ব্যবহারকারী নির্দেশিকা (Bengali User Guide)

### ১. পোর্টাল, নিরাপত্তা ও ডিভাইস লক নীতিমালা
- **অ্যান্ড্রয়েড মোবাইল অ্যাপ** (`মালিক / ওনার`, `ম্যানেজার`, `স্টাফ`): মোবাইলে শুধু দৈনন্দিন ও ব্যক্তিগত পোর্টাল থাকবে; সুপার অ্যাডমিন কোড APK-তে যুক্ত নেই।
- **ডেস্কটপ ওয়েব অ্যাপ:** বড় স্ক্রিনে দ্রুত হিসাব পরিচালনা, `Ctrl+K` সার্চ, CSV/JSON ডাউনলোড এবং শুধুমাত্র ওয়েব-ভিত্তিক **সুপার অ্যাডমিন কন্ট্রোল সেন্টার** (Google Authenticator **TOTP 2FA / AAL2** বাধ্যতামূলক)।
- **মোবাইল ব্রাউজার ব্লক:** ফোনের ব্রাউজার থেকে ওয়েব লিংকে গেলে **"অ্যান্ড্রয়েড অ্যাপ ব্যবহার করুন" (`Use the Android App`)** বার্তা দেখাবে।
- **১ মোবাইল + ১ ডেস্কটপ লগইন সীমা:** প্রতিটি আইডি একই সময়ে সর্বোচ্চ ১টি মোবাইল ও ১টি ডেস্কটপে লগইন থাকতে পারবে। নতুন কোনো ফোনে লগইন করলে আগের ফোনটি তাৎক্ষণিকভাবে স্বয়ংক্রিয়ভাবে লগআউট (`displaced`) হয়ে যাবে।

### ২. সুপার অ্যাডমিন পরিচালনা (শুধুমাত্র ওয়েব)
1. **প্রথম সুপার অ্যাডমিন সেটআপ:** Supabase Auth ড্যাশবোর্ড থেকে প্রথম ইউজার তৈরি করে `supabase/seed.sql` অনুযায়ী `super_admin` প্রোফাইল যুক্ত করুন এবং ওয়েব লগইনে TOTP QR কোড স্ক্যান করুন।
2. **ইউজার ও রোল ম্যানেজমেন্ট:** নতুন Owner, Manager বা Staff অ্যাকাউন্ট তৈরি, পাসওয়ার্ড রিসেট এবং অ্যাকাউন্ট সাসপেন্ড করা (সাসপেন্ড করলে তাৎক্ষণিক সব সেশন বন্ধ হয়ে যাবে)।
3. **লাইভ ডিভাইস মনিটর:** কার কোন ডিভাইস সক্রিয় আছে তা দেখা ও **ফোর্স লগআউট** করা।
4. **ব্যাকআপ এক্সপোর্ট:** কন্ট্রোল সেন্টারের **Export Backup** বাটন থেকে পুরো ডাটাবেজ ও ফাইল ইনভেন্টরির JSON ব্যাকআপ ডাউনলোড করা যাবে (যা `audit_logs`-এ সংরক্ষিত থাকবে)।

### ৩. মালিক (Owner) পোর্টাল
- **ওভারভিউ:** ৩ডি ওয়ালেট কার্ড (ট্যাপ করে ফ্লিপ করলে অ্যাকাউন্ট নম্বর দেখা যাবে), পার্টনার ইকুইটি কার্ড (`Q + পাওনা / − দেনা`, `Account B`), বকেয়া এজিং এবং প্রতিটি এন্ট্রিতে **হিসাবকারীর নাম ও ভার্সন (`Hishab: নাম (রোল) • v1`)**।
- **কাজ থেকে ইনকাম ও প্রফিট বণ্টন:** চুক্তির টাকা (`R`), সরাসরি খরচ ও বিল (`E`), এবং আদায় (`C`) হিসাব করে নিট লাভ (`P = R − E`)। তবে **বণ্টনযোগ্য লাভ (`Allocatable`)** কখনোই আদায়কৃত টাকা ও কোম্পানির ফ্রি-ক্যাশের বেশি হবে না।
- **কাজে ব্যয় ও পার্টনার ইনভেস্টমেন্ট স্প্লিট:**
  - `Operating` খরচ কোম্পানির লাভ-ক্ষতিতে যাবে; কোনো ওনার নিজের পকেট থেকে দিলে কোম্পানির কাছে তার **পাওনা (`Account B`)** বাড়বে।
  - `Shared Investment` মালিকদের ইকুইটি অনুপাতে `Q_i` হিসাবে ভাগ হবে (`Σ Q_i = 0`) এবং **Partner Investment Split & Settlement** স্ক্রিনে কে কাকে কত টাকা দিলে হিসাব শূন্য হবে তার সর্বনিম্ন ট্রান্সফার সাজেশন দেখাবে।

### ৪. ম্যানেজার ও স্টাফ পোর্টাল
- **ম্যানেজার:** নির্ধারিত ওয়ালেট ও অনুমোদিত সীমার মধ্যে নতুন কাজ, কালেকশন, ভাউচার ছবিসহ অপারেটিং খরচ এবং স্টাফ পে-আউট করতে পারবেন। নির্ধারিত সীমার (`৳10,000.00`) বেশি লেনদেন **Pending Approval** হয়ে মালিকের অনুমোদনের অপেক্ষায় থাকবে। ম্যানেজাররা পার্টনার ইনভেস্টমেন্ট বা কোম্পানির নিট লাভ দেখতে পারবেন না।
- **স্টাফ:** নিজের বর্তমান বেতন হার, শেষ বেতন (মোট সমন্বয়, অগ্রিম কর্তন, নগদ প্রদান, তারিখ ও মাধ্যম), মোট আয়, বাকি অগ্রিম, বকেয়া এবং **১-ট্যাপ PDF পে-স্লিপ** ডাউনলোড করতে পারবেন।

### ৫. পাসওয়ার্ড-সুরক্ষিত এডিট ও পিরিয়ড লক
- কোনো আর্থিক হিসাব পরিবর্তন বা বাতিল (Void) করতে হলে পূর্বের ও পরের তুলনা দেখে **নিজের পাসওয়ার্ড** এবং কমপক্ষে **১০ অক্ষরের কারণ** দিতে হবে।
- ১৫ মিনিটে পরপর **৫ বার ভুল পাসওয়ার্ড** দিলে ১৫ মিনিটের জন্য এডিট ব্লক হবে এবং ওনার ও সুপার অ্যাডমিনদের কাছে নিরাপত্তা সতর্কতা যাবে।
- কোনো মাস লক (`Period Lock`) করা থাকলে সেই মাসের পুরোনো তারিখে কোনো নতুন এন্ট্রি বা এডিট করা যাবে না।

---

## Part 3 — DEFAULT Assumptions for Client Confirmation

Please confirm or request adjustments to these active system defaults (`supabase/seed.sql`):
1. **Approval Threshold:** Transactions above **`৳10,000.00`** (`1,000,000` paisa) submitted by a Manager or single Owner enter `pending_approval` until approved by another Owner (or Super Admin if only one active Owner exists).
2. **Phone Web Policy:** `phone_web_blocked = true` — Mobile browsers (`< 600px` or mobile UA) are blocked and directed to the Android APK.
3. **Losses Treatment:** `losses_to_reserve = true` — Net job losses stay in Business Reserve rather than debiting Owner accounts directly.
4. **Company-Funded Investments:** `company_funded_expenses_split = false` — Only `shared_investment` expenses funded out-of-pocket by Owners are split in Partner Matrix (`Q_i`); wallet-funded expenses remain company operating/capital ledger entries.
5. **Partial-Month Payroll Proration:** `prorate_partial_months = true` — Partial months prorate strictly by exact calendar days in that month (28/29/30/31); unpaid leave is entered as a manual adjustment.
6. **External Delivery Secrets (`Resend` & `FCM`):** In-app notifications and PDF Payslip downloads work out of the box; automated external email & push delivery activates once `RESEND_API_KEY`, `RESEND_FROM_EMAIL`, and `FCM_SERVICE_ACCOUNT_JSON` secrets are added in Supabase Secrets.
