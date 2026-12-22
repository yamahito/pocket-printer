# Submitting to the App Store

The plan from December 2026. Background and reasoning are in [APP-STORE.md](APP-STORE.md).

## Settled

- **Free, with no in-app purchases or ads.** Declare as a **non-trader** under the EU Digital Services Act. Any donation link stays on a repo or org page, never in the app or on the pages it links to.
- **Individual enrolment.** My legal name shows as developer and seller on the listing.
- **Both printers' protocols come from MIT-licensed projects**: rbaron's catprinter, through dave9123's and jeremy46231's MXW01 forks, and yeicor/pd01printer and velikodniy/meowprint for the PD01. MIT only asks for its notice to be included, so the app needs an Acknowledgements screen.

## 1. Enrol in the Apple Developer Program

You need an iPhone, your Apple ID with two-factor authentication on, a photo ID (passport or driving licence), and a payment card.

1. **Check your Apple ID shows your legal name**, the one on your ID: Settings › [your name]. Apple verifies it against your ID and doesn't accept nicknames.
2. **Install the Apple Developer app** from the App Store, and open it.
3. Go to **Account**, sign in with your Apple ID, and tap **Enrol Now**.
4. **Confirm your personal details**: legal name, address and phone number. Choose **Individual / Sole Proprietor** when asked about the entity type.
5. **Scan your photo ID** if asked. The app takes you through it.
6. **Read and accept the Apple Developer Program License Agreement.**
7. **Pay** the yearly fee through your Apple ID (about £79). It renews automatically: you can turn that off later under Settings › [your name] › Subscriptions.
8. **Wait for the welcome email.** It usually takes up to 48 hours, sometimes longer if Apple asks for more information.

If the app won't let you enrol, use the web form at developer.apple.com/programs/enroll instead. It's slower, because Apple may phone or email to check your identity.

Once the welcome email arrives:

9. Sign in at **developer.apple.com/account** and note your **Team ID** (under Membership details). Send it to Claude, who will update the project's signing settings.
10. In **App Store Connect** (appstoreconnect.apple.com), accept any agreements shown on the home page. Free apps need nothing under Business beyond the standard agreement. Don't set up the Paid Apps agreement or the Small Business Program.
11. Under **Business › Digital Services Act**, declare yourself **not a trader**.
12. In **Xcode › Settings › Accounts**, sign in with the same Apple ID. Your team appears as a paid team, alongside your old Personal Team.

## 2. In the repository

Done:

- [x] Privacy manifests (`PrivacyInfo.xcprivacy`) for the app and share extension: no tracking, no data collected, UserDefaults used only through the App Group (reason `1C8F.1`)
- [x] `ITSAppUsesNonExemptEncryption = NO`, so uploads don't ask about encryption every time
- [x] Bluetooth permission text that no longer names one printer model

To do:

- [ ] **Signing**: switch both targets to the new Team ID. If Xcode says a bundle ID or the App Group is taken, change `com.yamahito` throughout (the README explains where)
- [ ] **Acknowledgements screen** with the MIT notices (scenarios first)
- [ ] **iPad: decide.** The project targets iPad as well as iPhone and Vision Pro, so the store wants 13-inch iPad screenshots and reviews the iPad layout, which isn't designed yet (backlog: "A layout for larger iOS devices"). Either design it, or drop iPad as a target: the iPhone version still runs on iPads, just not full-screen
- [ ] **Demo mode: decide** whether to build it before the first review ([DEMO-MODE.md](DEMO-MODE.md)), or submit with videos and add it after
- [ ] **README**: replace "Not for the App Store", and list supported printers (MXW01, PD01)

## 3. Public pages

The listing needs a **privacy policy URL** and a **support URL**, both public. That depends on the open GitHub organisation decision. Claude can write both pages: the privacy policy says nothing is collected, and images go only to the printer.

## 4. Upload (on the Mac)

1. Open the project, choose **Any iOS Device** as the destination, then **Product › Archive**.
2. In the Organizer: **Distribute App › App Store Connect › Upload**.
3. Do the same with **Any visionOS Device** for the Vision Pro version. Both go to the same app record.

## 5. App Store Connect

1. **Apps › + › New App**: platforms iOS and visionOS, name, primary language English (UK), the app's bundle ID, any SKU (e.g. `pocketprinter`). The name has to be unique on the store; App Store Connect tells you if it's taken.
2. **TestFlight**: add family as internal testers (Users and Access first), and send them the first build. No review needed.
3. **Pricing and Availability**: Free, all countries.
4. **App Privacy**: Data Not Collected; add the privacy policy URL.
5. **Age rating questionnaire**: no to everything, so the lowest rating.
6. **Listing**: subtitle, description, keywords, support URL, screenshots (iPhone 6.9-inch and Vision Pro, plus iPad if it stays). Claude can draft the text.
7. **App Review Information**: notes saying the app needs a MXW01 or PD01 printer, with videos of real prints attached, and how to use demo mode if it's in.
8. **Submit for Review.**
