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

- [x] **Signing**: the paid team kept Team ID `BURGC3PVY5`, which the project already uses
- [x] **Acknowledgements screen** (About › Acknowledgements) with each project's MIT notice. Written but not yet built or run: build on the Mac and run the tests
- [x] **Vision Pro dropped** for the first release (31 December 2026): pairing it with Xcode didn't work on the network available. Bring it back in an update
- [x] **iPad dropped** as a target for now: iPads run the iPhone version. An iPad layout stays in the backlog
- [x] **Demo mode**: submit with videos first; build demo mode after, or sooner if Apple rejects because it can't test ([DEMO-MODE.md](DEMO-MODE.md))
- [x] **README** updated, with the supported printers
- [x] **Listing text and review notes** drafted in [LISTING.md](LISTING.md)

## 3. Public pages

On GitHub Pages, from this repo. The pages are in `site/`, and `.github/workflows/pages.yml` publishes them whenever `site/` changes on main:

- Support: https://yamahito.github.io/pocket-printer/
- Privacy policy: https://yamahito.github.io/pocket-printer/privacy/

To switch it on: merge to main, make this repo public (Settings › General › Danger Zone), then under Settings › Pages choose **GitHub Actions** as the source and run the "Publish pages" workflow once from the Actions tab.

Both give tom@yamahito.net as the support email. It forwards to my normal Gmail (tested 31 December 2026).

## 4. Upload (on the Mac)

1. Open the project, choose **Any iOS Device** as the destination, then **Product › Archive**.
2. In the Organizer: **Distribute App › App Store Connect › Upload**.

## 5. App Store Connect

1. **Apps › + › New App**: platform iOS, name, primary language English (UK), the app's bundle ID, any SKU (e.g. `pocketprinter`). The name has to be unique on the store; App Store Connect tells you if it's taken.
2. **TestFlight**: add family as internal testers (Users and Access first), and send them the first build. No review needed.
3. **Pricing and Availability**: Free, all countries. Under **Apple Vision Pro**, untick making the iPhone app available on Vision Pro, as it hasn't been tested there in this form.
4. **App Privacy**: Data Not Collected; add the privacy policy URL.
5. **Age rating questionnaire**: no to everything, so the lowest rating.
6. **Listing**: subtitle, description, keywords, support URL, screenshots (iPhone 6.9-inch and 6.3-inch). Claude can draft the text.
7. **App Review Information**: notes saying the app needs a MXW01 or PD01 printer, with videos of real prints attached, and how to use demo mode if it's in.
8. **Submit for Review.**
