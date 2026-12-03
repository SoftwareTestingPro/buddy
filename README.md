# Buddy — App Training & End-to-End Flow Guide
 
## 1. App Purpose & Concept
**Buddy** is a platonic social meetup and companionship platform across India.
- **For Clients**: Find trusted local companions ("Buddies") for coffee, movies, city walks, shopping, gaming, fitness, or events in **verified public venues**.
- **For Buddies ("Offer Meetups & Earn")**: Turn free time into income by setting your own hourly rate, daily availability window, available days of the week, and activity categories, with direct UPI payouts after completed meetups.
- **Privacy & Safety**: Mobile numbers are never shared by the platform. Users coordinate via **in-app Meetup Chat**, and meetups are verified in person using **4-digit Start & End PINs**.

---

## 2. Onboarding & Authentication Flow
1. **Onboarding Slides (`OnboardingScreen`)**: First-time users see 4 swipeable slides explaining platonic meetups, earning potential, escrow/PIN safety, and a **Skip** / **Get Started** button.
2. **Google Sign-In (`GoogleLoginScreen`)**: Mandatory Google authentication.
3. **Profile Setup (`ProfileSetupScreen`)**: New users must complete:
   - Full Name (as per Aadhaar), Gender, Date of Birth (18+ required), Mobile Number, State, and City.
4. **Offline Guard (`_OfflineGuard`)**: If the device loses internet connectivity, a bottom red banner (`You are offline. Connect to internet to continue.`) appears and the app is greyed out and non-interactive until online.

---

## 3. Explore, Search & Filters
- **Search**: Search buddies by name, city, or bio, with an instant clear (`X`) button.
- **Filter Modal**:
  - **State & City**
  - **Activity Category** (Multiselect 2-column grid)
  - **Sort By**: `Recommended` (highest membership plan tier + Bayesian weighted rating), `Price: Low`, `Top Rated`
  - **Gender Preference**: `Everyone`, `Females`, `Males`
  - **Age Range**: `18–65`
  - **Max Hourly Rate**
- **Buddy Card & Profile (`BuddyDetailScreen`)**:
  - Shows plan badge (`STAR BUDDY`, `PREMIUM BUDDY`, `STANDARD BUDDY`, `BASIC BUDDY`), gender, age, rating & reviews, availability hours & days, bio, and open activities.

---

## 4. Requesting a Meetup & Split Payment
1. Client taps **Request Meetup** on a buddy's profile.
2. Selects **Activity**, **Date**, **Time** (validated against the buddy's `availabilityStartHour`–`availabilityEndHour` and `availableDays`), **Duration (hrs)**, **Public Meeting Point**, and optional **Notes**.
3. **Split Payment**:
   - If the client has a positive **Wallet Balance** (e.g., from ₹50 Inconvenience Compensation), they can check **Use Wallet Balance** to apply it toward the total.
   - The remaining amount is paid via **UPI / Card** into **Safety Escrow**.
4. Meetup is created in **`PENDING`** status with a randomly generated **4-digit Start PIN** (visible only to the client).

---

## 5. Meetup States & End-to-End Lifecycle

| State | Description | Available Actions |
|---|---|---|
| **`PENDING`** | Request sent; awaiting buddy response. | **Buddy**: `Confirm Availability`, `Suggest Time`, `Cancel meetup`.<br>**Client**: `Cancel meetup` (or `Accept` / `Decline` if buddy suggested a new time). |
| **`CONFIRMED`** | Buddy accepted the slot. Start PIN is active. | **Client**: Shares **Start PIN** in person; can `Chat` or `Cancel meetup`.<br>**Buddy**: Taps `Enter Start PIN & Begin Meetup`; can `Chat` or `Cancel meetup`.<br>**Both (after scheduled end time if never started)**: `Report No-Show`. |
| **`IN PROGRESS`** | Buddy verified the Start PIN. Live countdown timer runs. End PIN is generated for the client. | **Client**: Shares **End PIN** when meetup ends; can `Chat` or `Companion Left Early / Dispute`.<br>**Buddy**: Taps `Enter End PIN & Conclude`; can `Chat` or `Companion Left Early / Dispute`. |
| **`COMPLETED`** | Buddy verified the End PIN. Escrow is released to buddy's UPI (minus 10% platform commission, 2% gateway fee, ₹2.00 UPI fee, and any pending penalty debt). | **Both**: `Rate & Review` (once per meetup), view read-only `Chat`. |
| **`CANCELLED`** | Cancelled by client or buddy (with mandatory reason). | View **Cancellation Breakup** (amounts in 2 decimal places). |
| **`EXPIRED`** | Pending request not confirmed before `autoExpiryDeadline` (2 hours before meetup, or 20-minute Guaranteed Response Window for short-notice requests). | **Client**: 100% refund breakup shown.<br>**Buddy**: Payout breakup hidden. |
| **`DISPUTED`** | Either party flagged `Companion Left Early / Dispute` during `IN PROGRESS`. | Payout/refund paused; **Actual Meetup Duration** (from `startedAt` to dispute time) shown for admin review. |
| **`NO SHOW`** | Reported by either party after scheduled meetup end time when Start PIN was never entered. | Meetup closed; no further cancellations allowed. |

### PIN Security (5-Attempt Limit + Lockout)
- Both **Start PIN** and **End PIN** allow **5 attempts** per meetup.
- After 5 wrong attempts, PIN entry is **locked for 15 minutes** to prevent brute-forcing.

---

## 6. Cancellation, Refund & Inconvenience Compensation Matrix

| Who Cancelled | Timing / State | Client Impact | Buddy Impact |
|---|---|---|---|
| **Client** | `PENDING` | **100% Refund** (₹0 charges). | ₹0 payout. |
| **Client** | `CONFIRMED` (> 2 hrs before start) | **5% Cancellation Fee** deducted; **95% refunded** to original payment mode. | ₹0 payout. |
| **Client** | `CONFIRMED` (< 2 hrs before start) | **30% Cancellation Fee** deducted; **70% refunded**. | **+ ₹50.00 Inconvenience Compensation** credited to buddy's **Wallet** (not shown to client). |
| **Buddy** | `PENDING` | **100% Refund** to client. | ₹0 penalty. |
| **Buddy** | `CONFIRMED` (> 2 hrs before start) | **100% Refund** to client. | **₹50.00 Penalty** deducted from buddy's wallet (or added to `penaltyDebt` for next payout if wallet < ₹50). |
| **Buddy** | `CONFIRMED` (< 2 hrs before start) | **100% Refund** to original payment mode **+ ₹50.00 Inconvenience Compensation** credited to client's **Wallet**. | **₹150.00 Penalty** deducted from buddy's wallet (or added to `penaltyDebt` for next payout if wallet < ₹150). |

---

## 7. In-App Meetup Chat
- **Active** during `CONFIRMED` and `IN PROGRESS`; **Read-only** once `COMPLETED`, `CANCELLED`, `EXPIRED`, or `NO SHOW`.
- Includes **Quick-Reply Chips** (*"I've arrived at the meeting point"*, *"Running 5 mins late"*, *"What are you wearing?"*, *"I'm near the entrance"*).
- Unread messages show a red count badge on the **Chat** button and trigger an in-app notification.

---

## 8. Account Deletion Rules
- Deleting an account removes the user's profile, received reviews, and notifications from Supabase.
- Past **meetups** and **reviews given by the deleted user** are preserved for the other party (so buddy earnings, meetup counts, and ratings remain accurate). Clicking a deleted user's name in a meetup shows `"User no longer exists."`.
