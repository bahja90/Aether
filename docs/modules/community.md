# Community and privacy
Purpose: aggregate five-star ratings, private reports and optional usage events for catalog items.
Key files: Services/CommunityStore.swift; Views/WallpaperActions.swift, DiscoverView.swift, SettingsView.swift; Resources/PrivacyInfo.xcprivacy.
Interfaces: refresh GET ratings; rate POST ratings; report POST reports; recordDownload/recordActiveDay POST events only when opted in; deleteParticipation DELETE participation. Base: https://aetherart.app/api/. Mutations send X-Aether-Client; report details are capped at 1000 characters.
Gotchas: no app accounts. Aggregate response is server-owned; ownRatings is only local state. Failed deletion retains identifier for retry, disables sharing, and must not claim success. Personal imports have no community controls. Rating sorting keeps unrated items last.
If changing API or identity, check privacy disclosure, deletion semantics, error messages, backend abuse controls and admin access in the separate server repository. Client UUID is not secure authentication. Server authorization, retention and Access protection are UNVERIFIED here.
Tests: ProductPolishTests covers rating sort; no end-to-end API authorization/rating/report/deletion/retention tests found in this repo. Do not infer admin purchase metrics from StoreKit code.
