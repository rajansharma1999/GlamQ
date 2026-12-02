# GlamQ — Final Policy Gap Review: Cancellation, Convenience Fee, Payment Options & Glampoints

> **STATUS**: **DRAFT FOR REVIEW — NOT APPROVED FOR IMPLEMENTATION**  
> **Date**: 2026-10-21  
> **Document Version**: 5.2.0 (Final Unapproved-Assumptions Cleanup & Policy Consistency)  
> **Scope**: Architecture, Economics, and Product Design Review Only.  
> **Safety Notice**: This document is purely analytical. No application code, database migrations, Supabase configurations, live payment collections, fee amount recordings, or Glampoints deductions are authorized or implemented.

---

## 1. Executive Summary, Version History & Confirmed Guardrails

GlamQ is a service marketplace connecting **Customers**, **Shop Owners** (salons, barbers, beauty parlours), and **Platform Administrators**. Tagline: *"Your Time. Your Turn."*

### Document Version History
- **Version 5.0.0 (Policy Gap Review)**: Identified core operational gaps across Pay-at-Shop fee collection, late cancellation convenience fee refunds, Glampoints service redemption caps, rescheduling loopholes, and no-show dispute handling.
- **Version 5.1.0 (Policy Consistency Correction)**: Established a strict three-tier separation between **Cancellation Eligibility**, **Deferred Fee Amount Recording**, and **Unresolved Fee Collection**, eliminating premature recording of `cancellation_fee_paise = 200`.
- **Version 5.2.0 (Unapproved-Assumptions Cleanup — Current)**: Systematically audited and labeled all unapproved proposals and unverified assumptions:
  1. Labeled proposed 100% refunds for shop cancellations and declined shop-initiated changes as **proposals pending product-owner approval** rather than confirmed platform policy.
  2. Labeled temporary slot holds (5–10 min) as an **illustrative technical option**, not a confirmed requirement; noted that reservation rules, timeouts, and slot release require product-owner confirmation.
  3. Described delayed-payment refunds as **dependent on the selected payment provider's supported capabilities, verified integration behavior, and applicable terms**, rather than promising automatic refunds before verification.
  4. Labeled the proposed 24-hour no-show dispute channel as **unapproved**, identifying support coverage and dispute procedures as unresolved.
  5. Clarified that Glampoints (GP) redemption may avoid third-party payment gateway transaction fees, but still carries a **potential promotional, reward, or reimbursement cost to GlamQ**; it is not zero-cost.
  6. Preserved the strict three-tier separation of eligibility, deferred recording, and unresolved collection (no debt, negative balances, or carry-forward).

### Confirmed Product Owner Guardrails (Non-Negotiable)
1. **₹8 Customer Convenience Fee**: Proposed for both **Pay online** and **Pay at shop** options.
2. **Single Economic Charge**: The customer-facing "GlamQ convenience fee" (₹8) and the internal accounting "Platform fee" refer to the **exact same charge**, not two separate charges.
3. **Per-Booking Scope**: Assessed strictly once per logical booking (order), never per individual service line in a multi-service cart.
4. **Pending Cancellation is Free**: Cancellation while awaiting shop approval (`booking_status = 'pending'`) is always 100% free (₹0 fee).
5. **Formula 2 Remains Inactive**: The lead-time window candidate formula $W = \min(60, 5 \times \lfloor L / 10 \rfloor)$ is purely a candidate for review and remains strictly inactive pending explicit approval.
6. **Proposed Cancellation Fee is ₹2 Only When Conditions Met**: ₹2 remains the proposed cancellation fee amount only when policy eligibility conditions are satisfied; collection mechanism remains unresolved.
7. **Late Shop Confirmation Rule**: If the shop accepts a booking when remaining time is already $\le W$, apply the calculated fee window immediately with no extra grace period.
8. **Refund of ₹8 Convenience Fee on Eligible Late Cancellation**: Proposal under review — refunding the ₹8 convenience fee while retaining only the eligible ₹2 cancellation fee, subject to approved gateway capabilities. This remains an unapproved proposal, not a final rule.
9. **CRITICAL RULE — Fee Amount Recording is Deferred**: **Defer recording the cancellation fee amount until a collection method is approved**. Meeting eligibility conditions (`cancellation_fee_eligible = true`) does NOT automatically record, collect, deduct, or create a payable balance for ₹2 (`cancellation_fee_paise`).
10. **NO Customer Debt, Negative Balance, or Carry-Forward**: If the cancellation fee cannot be collected, **do not create a customer debt, negative balance, or automatic carry-forward to future bookings**. Leave it unresolved.
11. **Voluntary Glampoints Opt-In**: GP redemption is strictly optional and requires explicit customer consent every single time.
12. **GP Redemption Scope**: Evaluate GP for fees (₹8 convenience, ₹2 cancellation) and service amounts; service cap remains undecided.
13. **Rescheduling Baseline Under Review**: The proposed rescheduling timestamp baseline remains under review.
14. **15-Minute No-Show Grace Period Under Review**: A 15-minute arrival grace period after scheduled start is for evaluation only. Blocked cancellation is not proof of a no-show.
15. **Zero Implementation Authority**: No code changes, migrations, deployments, fee recordings, or point deductions are authorized.

---

## 2. Verified Current Implementation vs Proposed Policy

| Component | Verified Current Code Status | Proposed Policy Preference | Status / Alignment |
| :--- | :--- | :--- | :--- |
| **Cancellation Rule** | **Active in SQL**: Binary check (`supabase/migrations/20261011000001_booking_security_hardening.sql`). Confirmed bookings pay ₹2; pending pay ₹0. Lead time is ignored. | **Candidate Only (Formula 2)**: Dynamic lead-time fee window $W = \min(60, 5 \times \lfloor L / 10 \rfloor)$. | **Inactive pending approval.** Current binary SQL remains untouched. |
| **Pending Cancellation** | **Active**: ₹0 fee when cancelled while awaiting shop approval. | **Confirmed**: Cancellation while pending is always strictly **free (₹0 fee)**. | **Fully Aligned.** |
| **Cancellation Fee Amount** | **Active**: Fallback of ₹2 (200 paise) in `AppConstants.initialCancellationFee`. Retained 100% by GlamQ. | **Confirmed**: ₹2 remains the proposed fee amount when eligible. | **Aligned in principle; collection unresolved.** |
| **Fee Amount Recording** | **Current Code**: SQL currently sets `cancellation_fee_paise = 200` upon confirmed cancellation. | **Critical Correction / Confirmed Preference**: **DEFERRED**. Writing `cancellation_fee_paise` to database records, invoices, or ledgers is deferred until an approved collection method exists. | **Defers recording; prevents premature debt or unbacked charges.** |
| **Uncollected Fee Handling** | **Current Code**: Records fee in database table. | **Confirmed**: **NO customer debt creation, NO negative balances, and NO automatic carry-forward**. | **Confirmed Guardrail.** |
| **Convenience Fee Labeling** | **Current Code**: Described internally as "Platform fee" (`platformFeePaise = 800`) deducted from merchant payout on completed bookings. | **Confirmed**: Customer-facing label is **"GlamQ convenience fee"** (₹8). "Platform fee" is the internal accounting term for the *same* charge. | **Harmonized terminology.** |
| **Convenience Fee Scope** | **Current Code**: 1 platform fee recorded per booking. | **Confirmed**: Assessed **strictly once per logical booking (order)**, never per service line. | **Fully Aligned.** |
| **Payment Options** | **Current Code**: Enums exist (`directToShop`, `glamQCollected`), but no Razorpay/Stripe SDK or gateway webhooks are integrated. | **Confirmed**: Evaluate ₹8 fee for both **Pay online** and **Pay at shop**. | **Candidate proposals under review.** |
| **Glampoints (GP)** | **0% Implemented**: Zero tables, models, or UI code exist in the project today. | **Confirmed**: 10 GP = ₹1; 100 GP referrer / 50 GP referee; voluntary opt-in only. **No active deduction.** | **Design phase only.** |

---

## 3. Cancellation Policy: Candidate Formula 2 Evaluation

### 3.1 The Inactive Candidate (Formula 2)

$$W = \min\left(60, 5 \times \left\lfloor \frac{L}{10} \right\rfloor\right)$$

Where:
- **$L$ (Lead Time)**: Minutes between booking creation (or the proposed rescheduling baseline) and the scheduled start time.
  $$L = \frac{\text{scheduled\_time} - \text{baseline\_timestamp}}{60\text{ seconds}}$$
- **$W$ (Fee-Eligible Window)**: Minutes immediately preceding `scheduled_time` during which cancellation of a **confirmed** booking meets eligibility conditions.
- **Free Cancellation Leeway ($L - W$)**: Minutes during which the customer can cancel for free.
- **Cap**: The fee window $W$ is strictly capped at **60 minutes**.

### 3.2 Evaluation Table Across Requested Lead Times

| Lead Time ($L$) | Window ($W$) | Free Leeway ($L - W$) | Operational Behavior |
| :---: | :---: | :---: | :--- |
| **0 min** | **0 min** | 0 min | Immediate same-minute booking: Entire period is free leeway (**₹0 Free**). |
| **5 min** | **0 min** | 5 min | Short-lead booking: Fee window is 0 min (**₹0 Free**). |
| **9 min** | **0 min** | 9 min | Under 10 min threshold: Fee window is 0 min (**₹0 Free**). |
| **10 min** | **5 min** | 5 min | 5 min free leeway; final 5 min before slot is fee-eligible. |
| **15 min** | **5 min** | 10 min | 10 min free leeway; final 5 min before slot is fee-eligible. |
| **20 min** | **10 min** | 10 min | Balanced 50/50 split: 10 min free leeway, 10 min fee window. |
| **30 min** | **15 min** | 15 min | 15 min free leeway; final 15 min fee-eligible. |
| **45 min** | **20 min** | 25 min | 25 min free leeway; final 20 min fee-eligible. |
| **59 min** | **25 min** | 34 min | 34 min free leeway; final 25 min fee-eligible. |
| **60 min** | **30 min** | **30 min** | **Monotonic Step**: Exactly 30 min free leeway and 30 min fee window. |
| **61 min** | **30 min** | 31 min | 31 min free leeway; final 30 min fee-eligible. |
| **90 min** | **45 min** | 45 min | 45 min free leeway; final 45 min fee-eligible. |
| **120 min** | **60 min** | 60 min | **Convergence & Cap**: Window reaches maximum 60 min cap. |
| **> 120 min** | **60 min** | $L - 60$ min | Capped at 60 min. All time prior to the final hour before service is free. |

### 3.3 Boundary Rules & Technical Safeguards
1. **Pending Status Precedence**: While awaiting shop approval (`booking_status = 'pending'`), cancellation is **always free (₹0 fee)** regardless of $L$ or $W$.
2. **Late Shop Confirmation**: If the shop accepts a booking when remaining time is already $\le W$, apply the calculated fee window immediately without extra grace periods.
3. **Start Time Boundary**: Once `now() >= scheduled_time`, customer self-service cancellation is **blocked**.
4. **Time-Zone Invariance**: All timestamps stored as `TIMESTAMPTZ` (UTC). Differences computed in absolute epoch seconds.
5. **Server Clock Authority**: PostgreSQL `clock_timestamp()` is the sole clock authority. Client mobile device clocks are ignored.
6. **Status**: **Candidate only — strictly inactive**.

---

## 4. Policy Gap 1: Pay-at-Shop Convenience-Fee Collection Comparison

The proposed ₹8 convenience fee applies to both **Pay online** and **Pay at shop** options. Four collection models are compared below:

| Evaluation Criterion | Option A: Separate Digital Payment at Booking | Option B: Customer GP Redemption (80 GP) | Option C: Digital Collection at a Later Point | Option D: Shop Collection on GlamQ's Behalf |
| :--- | :--- | :--- | :--- | :--- |
| **1. Customer Experience & Friction** | Customer pays ₹8 via UPI/Card at booking; service amount paid directly to shop. Modest friction. | 1-tap cashless redemption using loyalty points. Zero payment friction for repeat customers. | High friction: Customer must return to the app after service to pay an invoice. High abandonment. | Confusing: Customer must pay two separate amounts at counter (service to shop, fee to GlamQ). |
| **2. Payment Processing Costs** | Gateway transaction charges apply to the ₹8 micropayment (terms not yet verified). | **Avoids gateway transaction fees**. However, **GP redemption carries a potential promotional, reward, or reimbursement cost to GlamQ**. It is not zero financial cost. | Gateway charges apply later, plus costs for push notifications and reminder SMS. | Zero gateway fees, but high cost of manual bookkeeping, banking transfers, and disputes. |
| **3. Failed / Delayed Payments** | Failed payment caught at checkout. **If payment fails, slot is released; no booking confirmed; no debt created.** | If GP balance is insufficient, checkout alerts user. Slot released; no debt created. | High failure rate: Customers ignore post-service payment links once service is completed. | High dispute rate: Salon may claim customer refused to pay cash, creating unreconciled gaps. |
| **4. Booking Reservation & Slot Release** | Slot held temporarily with short TTL during payment; confirmed only upon gateway success. | Slot confirmed instantly upon atomic server GP ledger debit. | Slot confirmed at ₹0 upfront; risk of holding capacity for uncollected fees. | Slot confirmed at ₹0 upfront; risk of merchant failing to remit platform fee. |
| **5. Refunds** | Proposed gateway refund rail if cancelled in free window or by shop (pending gateway approval). | Instant atomic database restoration of 80 GP if cancelled in free window or by shop. | Pending digital invoice voided; zero refund processing required. | Shop collected cash; GlamQ must debit shop or ask shop to return cash. Highly error-prone. |
| **6. Reconciliation Complexity** | Automated 1-to-1 matching between gateway transaction ID and booking ID. | Perfect internal audit trail in `public.glampoint_ledger`. | Complex tracking of open receivables and ageing unpaid invoices. | **Extreme Complexity**: Reconciling manual cash collections across hundreds of salons. |
| **7. Customer Trust & Double-Charge Risk** | Clear receipt: Customer sees ₹8 platform charge paid and service price owed to shop. Low risk. | Transparent: Customer sees 80 GP deducted and exact cash owed to shop. Zero risk. | Low trust: Customer feels annoyed by post-service follow-up billing. | High risk: Customer suspects salon is overcharging or adding hidden counter fees. |

### 4.1 Payment Lifecycle, Failure, Retry, and Reservation Behavior
To prevent ghost bookings, race conditions, or unauthorized debt:
1. **Pre-Reservation Hold (Illustrative Technical Option)**: A temporary reservation hold (e.g. 5 to 10 minutes) is an illustrative technical option under evaluation to prevent double-booking while a customer completes payment. **This is not an approved requirement**. Booking reservation mechanics, holding duration, session timeout, and slot-release behavior need explicit confirmation and approval from the product owner.
2. **Payment Failure**: If the digital payment fails (e.g. UPI decline, bank timeout, insufficient funds):
   - **The booking is NOT reserved and NOT confirmed**.
   - The slot is immediately released back to general availability.
   - **No customer debt is created**.
   - **No negative balance or penalty is assessed**.
   - Customer is shown: *"Payment could not be completed. Your booking was not reserved. Please try again."*
3. **Retry Behavior**: The customer may retry the transaction using an alternative payment method (e.g. switching from UPI to Cards or opting into 80 GP redemption) within the hold window or by restarting checkout.
4. **Delayed Payment Success & Refunds**:
   - If a customer completes payment but closes their mobile app before redirect completes, backend webhook handling uses idempotent references to verify if the reservation hold is still active.
   - If the slot expired and was reassigned, issuing a refund is **dependent on the selected payment provider's supported capabilities, verified integration behavior, and applicable terms**. Automatic refunds cannot be promised as platform policy prior to gateway technical verification and commercial agreement.
5. **Voluntary GP Opt-In Behavior**:
   - GP redemption is **never selected by default**.
   - The customer must explicitly check an opt-in toggle (*"Redeem 80 Glampoints to cover the ₹8 convenience fee"*).
   - If the customer has fewer than 80 GP, the option is disabled with clear text: *"Insufficient Glampoints (Balance: X GP)"*.
   - The system must **never** perform partial unconsented deductions or create a negative GP balance.

> **Status**: **Unresolved — for review only**. No collection method is selected or activated.

---

## 5. Policy Gap 2: Cancellation Eligibility, Fee Recording, Collection, and Refunds

### 5.1 Strict Three-Tier Distinction (Critical Correction)
To ensure absolute accounting integrity and prevent unauthorized customer charges or premature debt creation:

```
[ Tier 1: Cancellation Eligibility ]
  • Pure logical policy evaluation (e.g. cancelled inside window W on confirmed booking).
  • Evaluates whether conditions for a fee are met (cancellation_fee_eligible = true).
  • Evaluates fee amount guideline (₹2 / 200 paise).
           │
           ▼
[ Tier 2: Fee Amount Recording (DEFERRED) ]
  • Writing a monetary charge into database columns (cancellation_fee_paise) or financial ledgers.
  • DEFERRED per owner preference until an approved collection method exists.
  • Does NOT create an account debt, invoice, or financial liability.
           │
           ▼
[ Tier 3: Actual Collection / Payment Status ]
  • Physical transfer of funds (gateway capture or GP deduction).
  • If collection is unavailable: NO customer debt, NO negative balance, NO carry-forward.
  • Left unresolved per owner preference.
```

### 5.2 Scenario Matrix

| Scenario | Tier 1: Eligibility | Tier 2: Fee Amount Recording | Tier 3: Collection / Payment Status | Proposed Convenience Fee (₹8) Treatment |
| :--- | :--- | :--- | :--- | :--- |
| **1. Pending Cancellation** | **₹0 Free**: Ineligible. | ₹0 (No fee assessed). | ₹0 (Nothing owed or collected). | 100% Refunded (if paid online) or Voided. |
| **2. Free Confirmed Cancellation ($> W$)** | **₹0 Free**: Ineligible (outside window). | ₹0 (No fee assessed). | ₹0 (Nothing owed or collected). | 100% Refunded (if paid online) or Voided. |
| **3. Late Customer Cancellation ($\le W$) — Online Paid** | **Eligible**: Policy conditions met (`eligible = true`). | **Deferred**: Subject to approved gateway refund deduction capability. | **Unresolved**: Proposed deduction from refund subject to gateway approval; otherwise uncollected. | **Proposed: 100% Refunded** (Proposal pending product-owner approval & gateway capability). |
| **4. Late Customer Cancellation ($\le W$) — Pay at Shop** | **Eligible**: Policy conditions met (`eligible = true`). | **Deferred**: Unrecorded in financial ledger. | **Uncollected & Unresolved**: **No debt created; no carry-forward**. | If Option A used: proposed refund. If Option B used: 80 GP restored. (Pending approval). |
| **5. Shop Cancels or Declines** | **₹0 Free**: Ineligible (merchant fault). | ₹0 (No fee assessed). | ₹0 (Nothing owed). Customer protection recommended. | **Proposed: 100% Refunded or GP restored** (Proposal pending product-owner approval). |
| **6. Declined Shop-Initiated Changes** | **₹0 Free**: Ineligible (customer protected). | ₹0 (No fee assessed). | ₹0 (Nothing owed). | **Proposed: 100% Refunded or GP restored** (Proposal pending product-owner approval). |
| **7. Cancellation Attempted After Start** | **Blocked**: Voluntary cancellation closed. | ₹0 (Not assessed via cancellation). | Not collected via cancellation route. | Retained pending appointment resolution. |
| **8. Failed or Duplicate Payment Attempt** | **₹0 Free**: Ineligible (transaction void). | ₹0 (No fee assessed). | ₹0 (No funds captured; slot released). | ₹0 (Voided immediately; pending gateway behavior). |

### 5.3 Refunds and Payment-Provider Processing Costs
- **Customer Refund vs Provider Fee**: When an online booking is refunded, the customer receives their gross eligible refund. However, payment aggregators (e.g. Razorpay, Cashfree, Stripe) typically levy non-refundable Merchant Discount Rates (MDR) or fixed transaction fees on the original payment collection.
- **Provider Pricing Evidence Caveat**: Specific provider fee percentages or fixed costs are **not yet verified for GlamQ**. Generic processing percentages (e.g. 2%) must **not** be presented as established platform facts without verified provider contract schedules. GlamQ recognizes that issuing a 100% refund on an online convenience fee may result in the platform absorbing an unrecoverable gateway processing loss.
- **Refund Policy Status**: Refunding the ₹8 convenience fee on late customer cancellations, as well as full refunds on shop cancellations and declined shop-initiated changes, are **proposals pending product-owner approval**, not confirmed platform rules.

---

## 6. Policy Gap 3: Glampoints Redemption Design & Service Cap Analysis

### 6.1 Fixed Conversion Model
- **Exchange Rate**: **10 GP = ₹1.00** ($1\text{ GP} = 10\text{ paise}$).
- **Equivalents for Review**:
  - **₹8.00 Convenience Fee = 80 GP**
  - **₹2.00 Cancellation Fee = 20 GP** *(Subject to approved collection model)*
- **Voluntary Opt-In Only**: GP redemption is strictly optional. **The system must NEVER automatically deduct Glampoints**.
- **Financial Cost Caveat**: While GP redemption avoids a third-party gateway fee, it represents an internal platform reward liability or reimbursement obligation to the shop. It is **not** zero financial cost to GlamQ.

### 6.2 Service-Value Redemption Cap Analysis
- **Cap Scope**: The percentage cap applies **strictly to the eligible service subtotal** (e.g. ₹500 haircut), excluding platform convenience fees and excluding any statutory taxes.
- **Precedence of Other Discounts**: Any shop-funded promotional discounts, seasonal sales, or merchant coupons must be deducted from the service price *first*. The GP redemption cap applies strictly to the remaining customer-payable net service subtotal.
  - *Example*: A ₹600 service with a ₹100 salon discount leaves a net service subtotal of ₹500. A 30% cap permits a maximum GP redemption of ₹150 (1,500 GP), not ₹180.
- **Unverified Funding Model Caveat**: The platform funding model and GlamQ's actual financial exposure (e.g. whether GlamQ reimburses the salon in cash from a central marketing budget, or whether salons co-fund point redemptions) are **not yet verified, budgeted, or modeled**.

| Cap Option | Customer Savings on ₹500 Haircut | Customer Savings on ₹1,000 Package | Margin Exposure & Fraud Risk | Status |
| :---: | :--- | :--- | :--- | :--- |
| **20% Cap** | Max discount: **₹100** (1,000 GP)<br>Customer pays ₹400 cash | Max discount: **₹200** (2,000 GP)<br>Customer pays ₹800 cash | Very safe; low promotional liability; salon receives 80% direct cash. | Under Review (Conservative). |
| **30% Cap** | Max discount: **₹150** (1,500 GP)<br>Customer pays ₹350 cash | Max discount: **₹300** (3,000 GP)<br>Customer pays ₹700 cash | Balanced customer savings while ensuring salon receives 70% immediate cash. | **Recommended for Review**. |
| **50% Cap** | Max discount: **₹250** (2,500 GP)<br>Customer pays ₹250 cash | Max discount: **₹500** (5,000 GP)<br>Customer pays ₹500 cash | High consumer excitement, but higher platform financial liability and bot referral risk. | Under Review (Aggressive). |

> **Status**: **Unresolved — for review only**. A 30% cap is recommended for review, but no cap is approved or active.

---

## 7. Policy Gap 4: Rescheduling & No-Show Policies

### 7.1 Rescheduling Policy & Safeguards Comparison

- **Proposed Baseline**: **The rescheduling timestamp is the proposed new baseline for calculating lead time $L$**.
  $$L_{new} = \frac{\text{new\_scheduled\_time} - \text{rescheduled\_at}}{60\text{ seconds}}$$

| Rescheduling Safeguard | Mechanism | Trade-Off & Customer Fairness | Recommendation Status |
| :--- | :--- | :--- | :--- |
| **1. Block Rescheduling Within Window $W$** | Customer cannot reschedule if remaining time $\le W$. | Prevents fee-window evasion (pushing a slot starting in 10 mins to next week to cancel free). Customers with emergencies must contact salon. | **Recommended for Review**. |
| **2. Allow Rescheduling with Revised Window** | Customer can reschedule anytime, but new slot immediately inherits dynamic window $W_{new}$. | High customer flexibility, but allows evasion if new slot is set far in the future. | Less effective against abuse. |
| **3. Limit Repeated Rescheduling** | Maximum of **1 or 2 customer-initiated reschedules** per booking. | Prevents indefinite slot hoarding while accommodating genuine schedule changes. | **Recommended for Review (Max 2)**. |
| **4. Shop-Initiated Changes & Delays** | If the salon delays or reschedules, proposing 100% free cancellation / refund is recommended. | Cancellation remains free if customer declines revised time. Salon delays must never penalize the customer. | **Proposal pending product-owner approval**. |
| **5. Customer Exceptions & Fairness** | Emergency exceptions handled via salon agreement or platform support. | Balances automated fraud prevention with customer goodwill in unexpected situations. | **Proposal pending operational review**. |

> **Status**: **Unresolved — for review only**. No safeguard is activated.

### 7.2 No-Show Policy (Candidate for Review)

- **Grace Period**: Evaluate a **15-minute arrival grace period** following `scheduled_time` (authoritative server UTC).
- **Blocked Cancellation is NOT Proof of No-Show**: Blocking a late self-service cancellation at or after start time simply closes the self-service cancellation window; it does **not** prove or assume the customer is a no-show. The customer may arrive 5 minutes late and proceed with service normally.
- **Operational Distinctions & Safeguards**:
  - *Arrival Verification*: Verified when the customer presents at the salon and the shop owner marks check-in, verifies a booking OTP/QR, or advances queue status.
  - *Shop Delays*: If the salon is running behind schedule and the customer is waiting, the customer must **never** be marked as a no-show.
  - *Service in Progress*: Once `queue_status = 'inService'`, no-show status is permanently disabled.
  - *No-Show Authorization*: Salon owner may mark "Customer No-Show" only after `now() >= scheduled_time + interval '15 minutes'`.
  - *Dispute Handling*: A proposed 24-hour dispute channel is **unapproved**. Operational support coverage, dispute escalation workflows, and evidentiary standards remain **unresolved**.

> **Status**: **Unresolved — for review only**. All no-show rules remain inactive.

---

## 8. Summary of Contradictions, Open Decisions & Recommended Defaults

| Policy Issue | Confirmed Owner Preference | Reviewer Recommendation (For Review Only) |
| :--- | :--- | :--- |
| **1. Pay-at-Shop Fee Collection** | Convenience fee is ₹8; no customer debt if uncollected. | **Evaluate Option A (Digital UPI ₹8) + Option B (80 GP)**. Avoid Option D (shop counter collection). |
| **2. Fee Amount Recording** | Defer recording fee amount until collection method approved. | **Confirmed**: Distinguish eligibility from recording. Fee amount recording is deferred; no debt created. |
| **3. Glampoints Service Cap** | Service redemption permitted; cap is undecided. | **Recommend 30% Service Cap** on base service price (excludes fees); funding model unverified. |
| **4. Rescheduling Safeguards** | Rescheduling timestamp is new baseline for $L$. | **Recommend blocking customer rescheduling within window $W$**; limit to max 2 reschedules. |
| **5. Late Cancellation Fee Refund** | Propose refunding ₹8 convenience fee and retaining only ₹2 cancellation fee. | **Proposal under review**: Depends on gateway refund deduction; platform absorbs processing loss. |
| **6. Shop Cancellation & Change Refunds** | Propose full refund on merchant cancellation or declined change. | **Proposal pending approval**: Protect customer trust, subject to gateway capabilities. |
| **7. Uncollected Cancellation Fee** | No customer debt; no carry-forward. | **Confirmed**: Record eligibility only; leave fee uncollected and unresolved. |
| **8. No-Show Grace Period & Disputes** | Evaluate 15-minute grace period from `scheduled_time`. | **Recommend 15-minute arrival grace window**; dispute channel and support coverage unresolved. |

---

## 9. Next Safe Implementation Roadmap (When Approved)

```
[ Step 1: Formal Product Owner Decisions ]
  ├── Formally confirm Formula 2 adoption
  ├── Select Pay-at-Shop collection model (Option A + B recommended)
  ├── Confirm slot reservation hold timeout and release behavior
  ├── Select Glampoints service cap (30% recommended)
  ├── Approve refund rules (late cancellation, shop cancellation, declined changes)
  └── Select rescheduling exploit safeguards
           │
           ▼
[ Step 2: Database Schema & Migration Authoring ]
  ├── Add referral_codes, user_referrals, glampoint_balances, glampoint_ledger
  └── Add convenience_fee_paise to bookings table (no customer debt tables, no premature cancellation_fee_paise recording)
           │
           ▼
[ Step 3: Domain & Repository Implementation in Flutter ]
  ├── Update models for convenience fee and Glampoints
  └── Add abstract rewards repository contracts
           │
           ▼
[ Step 4: Presentation UI & Verification ]
  ├── Checkout convenience fee & GP toggle
  ├── Refer & Earn screens
  └── Comprehensive automated tests (analyze & test)
```

> **REMINDER**: No code, migrations, deployments, fee recordings, or point deductions may begin until Step 1 choices are formally approved by the product owner.
