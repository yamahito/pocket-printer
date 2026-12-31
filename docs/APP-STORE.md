# Distribution and the App Store

Reference notes on TestFlight, the App Store and EU rules, gathered in November and December 2026. Apple's rules and UK regulation change often, so check the details again before acting on them. The steps for this app are in [SUBMISSION.md](SUBMISSION.md).

## Decided

- **Free, with no in-app purchases or ads.**
- **If there's ever a tip jar, Apple's 15% is fine** (Small Business Program).
- **Supported printers are listed explicitly**, starting with the MXW01 and PD01. Other models, and contributions adding them, stay possible: they plug in through `PrinterTransport`.
- **A demo mode** may follow, so App Review and curious people can try the whole flow without a printer. Draft scenarios are in [DEMO-MODE.md](DEMO-MODE.md).

## TestFlight

- **Internal testers** (up to 100) don't need a beta review. Each has to be added to the App Store Connect team with their Apple ID, with a minimal role.
- **External testers** (up to 10,000) join through a public link, without being added to the team. The first build of each version gets a light beta review.
- **Every build expires after 90 days**, internal or external. Testers install the TestFlight app once and it updates them. A new build is needed at least every three months, or the app stops opening.
- **Installing from Xcode over a cable** to a registered device lasts about a year, but doesn't update itself.

## EU trader status (Digital Services Act)

Every developer has to declare whether they are a "trader", even with no apps in the EU. Traders have their address, phone number and email shown on their EU App Store pages.

- **With only free apps and no in-app purchases, ads or links to a business, declaring as a non-trader looks justified.** Earning from apps (a price or in-app purchases, at any size) makes you a trader, and ads probably do too. Apple doesn't say outright that a free hobby app is non-trader: it's a self-declaration. [Apple's help page](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-compliance-information), [RevenueCat's reading](https://www.revenuecat.com/blog/growth/am-i-a-trader-and-other-existential-questions-for-developers), [MacRumors](https://www.macrumors.com/2024/08/15/app-store-trader-requirement-eu-october/).
- **A tip jar would very likely make the developer a trader.** The alternative would be not listing the app in EU countries.
- **A donation link only on the repo page probably doesn't, but it's a grey area.** Occasional donations that unlock nothing and don't cover costs look like a hobby accepting gifts, not a business. There's no Apple or EU guidance on donations outside the store. To keep it clean:
  - Put the donation link only on the repo page, not on the support or privacy pages the app links to. A donation button one tap from the app ties the money to the app, and could also fall foul of rule 3.1.1.
  - Keep any mention of donations out of the app itself.
  - Call it a donation or sponsorship, never payment for the app.
  - Look again if donations become regular or meaningful. Then switch to trader, or drop the EU stores.
  - This is a reading of the rules, not legal advice.
- Apple's help page describes setting trader status per app, but forum replies say it belongs to the account.

## Covering the fee

- **Tip jar through in-app purchase**: allowed, as consumable "coffee" purchases that unlock nothing. Needs the Small Business Program (15%), the Paid Apps agreement, bank details and tax forms.
- **A "Buy Me a Coffee" link inside the app**: not allowed on the UK store for now. Rule 3.1.1 says payments must go through in-app purchase. The CMA consulted on allowing external links (closed July 2026) but had made no final decision at the time of writing. [9to5Mac](https://9to5mac.com/2026/07/29/apple-pushes-back-against-uk-proposal-to-loosen-app-store-payment-rules/)
- **Links outside the app** (website, README, GitHub Sponsors, Ko-fi) are always fine.
- Tips on a niche utility rarely cover the fee.

## Getting through App Review

1. **The reviewer has no printer.** Attach videos of real prints to the review notes, and add demo mode if Apple can't test without one.
2. **Trademarks**: no printer brand in the app name or icon. "Works with MXW01 printers" in the description is fine. App names must be unique on the store.
3. **Licences**: MIT and Apache 2.0 code is fine, with their copyright and licence text included in the app (About › Acknowledgements), plus any Apache NOTICE file. GPL and LGPL code can't go in.
4. **Paperwork**: privacy policy and support URLs, the privacy label, a privacy manifest, Bluetooth permission text, the encryption declaration, the age rating questionnaire, and screenshots. The checklist is in [SUBMISSION.md](SUBMISSION.md).

## Running it

- **Apple requires the latest Xcode and SDK for new uploads each spring**, so expect at least one update a year. If the membership lapses, the app leaves the store; installed copies keep working, but TestFlight builds still expire.
- **Hosting**: GitHub Pages on a free plan needs a public repo. The support and privacy pages are published from `site/` in this repo.
- **What Claude can help with**: reading and replying to App Store reviews through the App Store Connect API (an Admin key: the "Customer Support" role is reported to be refused when replying), sorting support email, turning bug reports into GitHub issues, fixing them test-first, and reading TestFlight feedback. Crash logs from Xcode Organizer and anything needing a real printer still need a person.
