"""Public, self-hosted privacy and deletion resources; no cookies or analytics."""
from html import escape
from pathlib import Path

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, Response

router = APIRouter(tags=["privacy information"])
ROOT = Path(__file__).with_name("privacy_ui")
HEADERS = {"Content-Security-Policy": "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
           "Referrer-Policy": "no-referrer", "Cache-Control": "no-store"}


def page(title, body, *, allow_popups=False):
    return HTMLResponse('<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
        f'<title>{escape(title)} · Beat my track</title><link rel="stylesheet" href="/privacy/style.css">'
        '<body><a class="skip-link" href="#main">Skip to content</a>'
        '<header class="site-header"><a class="wordmark" href="/" aria-label="Beat my track home">'
        '<img src="/site/game-logo-v1.svg" width="1800" height="536" alt=""></a>'
        '<nav aria-label="Account and information"><a href="/">Home</a><a href="/privacy">Privacy</a>'
        '<a href="/community-rules">Community rules</a><a href="/account-deletion">Delete account</a></nav></header>'
        f'<main id="main" tabindex="-1"><p class="eyebrow">Beat my track · Account &amp; information</p><h1>{escape(title)}</h1>{body}</main>'
        '<footer class="site-footer"><a href="/">Beat my track</a><span>Account &amp; information</span></footer></body></html>',
        headers={**HEADERS, **({"Cross-Origin-Opener-Policy": "same-origin-allow-popups"} if allow_popups else {})})


@router.get("/privacy/style.css", include_in_schema=False)
def style():
    return Response((ROOT / "style.css").read_text(encoding="utf-8"), media_type="text/css", headers=HEADERS)


@router.get("/privacy/deletion.js", include_in_schema=False)
def script():
    return Response((ROOT / "deletion.js").read_text(encoding="utf-8"), media_type="text/javascript", headers=HEADERS)


@router.get("/privacy", response_class=HTMLResponse)
def policy(request: Request):
    s = request.app.state.settings
    developer = escape(s.privacy_developer_name)
    contact = escape(s.privacy_contact_email) if s.privacy_contact_email else "[Privacy contact — to be confirmed]"
    if not s.privacy_contact_email and (not s.privacy_developer_name.strip() or s.privacy_developer_name.startswith("[")):
        placeholder = '<aside>Pre-release information. Developer identity and privacy contact are awaiting confirmation.</aside>'
    elif not s.privacy_contact_email:
        placeholder = '<aside>Pre-release information. A privacy contact has not yet been provided.</aside>'
    elif not s.privacy_developer_name.strip() or s.privacy_developer_name.startswith("["):
        placeholder = '<aside>Pre-release information. Developer identity is awaiting confirmation.</aside>'
    else:
        placeholder = ""
    return page("Privacy policy", f'''{placeholder}<p>Version bmt-privacy-v1 · 14 October 2026</p>
<h2>Who operates the game</h2><p>{developer}. Privacy contact: {contact}.</p>
<h2>What stays on your device</h2><p>Local tracks, car dirt and washing, local records and game preferences stay on your device. Your saved car paint, parts and stickers remain on your device; when you use Weekly Rivalry, a copy of those appearance choices is shared with the drivers in your rivalry to display your car on the podium. Local play is available without an online account. Saved sign-in credentials are protected by Windows DPAPI or Android Keystore; platforms without protection use memory-only sign-in.</p>
<h2>Online accounts and racing</h2><p>Google supplies a verified identity identifier for sign-in. We store that identifier, an account identifier, your racing name and selected country; we do not use Google email addresses to link accounts. Online play sends published track documents, race tickets, recorded driving controls, rewind events, creator-test movement evidence, ratings and competition participation. The server uses these records to verify race results, generate race ghosts and maintain standings. We also store versioned public-sharing acceptance, private player blocks and the reports or appeals you send to the moderation owner. Staff can inspect report evidence and record content or account decisions in Backend Studio; other players cannot read your reports or block list.</p>
<h2>Optional usage and performance information</h2><p>The game asks whether you want to share optional analytics. This is off until you choose to enable it. It includes menu and race observations, limited timing and performance summaries, device model, operating system, renderer/settings, network category counts and selected server request IDs. It excludes authentication credentials, request bodies and full request URLs. Change the choice in Settings → Privacy; disabling it stops collection/uploads and clears pending observations on that device. Verified online results and essential security processing still operate.</p>
<h2>Providers, ads and purchases</h2><p>Google processes Google sign-in. We use hosting and storage services to run the game. Android development builds include Google Mobile Ads 25.5.0 for test ads and may offer simulated purchases, which do not charge money. Google's ads SDK can process network addresses, advertising/app-set identifiers, interactions and diagnostic information for advertising, analytics and fraud prevention. Our optional analytics choice controls our own observations; provider SDK processing has separate controls. See <a href="https://developers.google.com/admob/android/privacy/play-data-disclosure">Google's SDK data disclosure</a> and <a href="https://policies.google.com/privacy">Google's privacy policy</a>. Production ads or purchases require matching provider disclosures, consent where required, and updated store declarations before release. Optional analytics goes to our backend.</p>
<h2>Retention</h2><p>Scheduled processing normally removes raw optional observations after {max(7, s.telemetry_raw_days + 1)} days, including the receipt retry allowance. Prepared reporting facts expire after {s.telemetry_fact_days} days; facts with no account identifiers may remain until expiry. Ordinary superseded race evidence follows the configured {s.retention_days}-day reference-aware retention. Account deletion removes private evidence through a resumable worker, including file cleanup after active storage leases expire. Service outages or active leases can delay physical cleanup; operators must monitor its progress. Minimal purchase token digests and transaction records are retained for up to {s.privacy_purchase_days} days for replay/fraud prevention. Deletion retry receipts expire after 90 days. Backups must expire within the configured {s.privacy_backup_days}-day period; erasure records are reapplied before any restored service becomes available.</p>
<h2>Deleting your account</h2><p><a href="/account-deletion">Request deletion here</a> or use Manage account → Delete account in the game. We remove Google identity links and credentials, racing name, country, shared car appearances, account-linked optional observations, private recordings and recovery data. Existing published tracks, their authored titles/content and historical standings remain. Their author/player is shown as “Removed account”; the creator metadata in published track files is redacted. The remaining opaque historical identity cannot sign in. Signing in again creates a separate account and does not reclaim those records.</p>
<p>Deletion removes online account access and balances. It does not delete your Google account, cancel any provider subscription, or erase local tracks, car condition or cosmetics. Clear local app data yourself if you want those removed. Tracks you intentionally named or designed to contain personal information may still contain it; contact us about that content. Previously downloaded public copies are outside our control. Minimal erasure records prevent restoration of a removed account from backups.</p>
<h2>Security and your choices</h2><p>Authentication and transmission use protected credentials and HTTPS in release environments. Access to private service data is restricted. Use Settings > Privacy > Community safety to report public content or players, check reports, appeal a resolved report and manage blocks. Account deletion removes terms acceptance and block preferences and erases your private report text while retaining a nonpersonal moderation history. You can change your racing profile, disable optional analytics, request account deletion, and contact the privacy contact above about access, correction, processing or retained content.</p>''')


@router.get("/account-deletion", response_class=HTMLResponse)
def deletion_page(request: Request):
    configured = bool(request.app.state.settings.google_web_client_id)
    return page("Delete your account", '''<p>Remove your Beat my track online account even if you have uninstalled the game.</p>
<section><h2>What happens</h2><p>Your sign-in identity, racing name, country, private recordings and account-linked analytics are removed. Published tracks and historical standings remain under <strong>Removed account</strong>. Signing in again starts a separate account.</p><p>Local tracks, paint, parts and car condition on your device remain. This does not delete your Google account or cancel a provider subscription. Minimal purchase/security records and expiring backups follow the <a href="/privacy">privacy policy</a>.</p></section>
<button id="signin"''' + ("" if configured else " disabled") + '''>Verify with Google</button>
<section id="confirm" hidden><h2>Confirm deletion</h2><p>Account: <strong id="name"></strong></p>
<h3>What you will permanently lose</h3><ul id="benefits"></ul>
<p><strong>Deleting this whole account permanently removes these balances, online unlocks and remaining ad-free access, including paid benefits. They cannot be restored or transferred to a new account. Reinstalling the game does not recover a deleted account.</strong></p>
<p>Your private online data and account access will also be removed. Published tracks and historical results stay under “Removed account”. Local tracks, car condition and local cosmetics stay on your device. Mandatory consumer rights and outstanding purchase claims remain.</p>
<label><input id="agreement" type="checkbox"> I understand that this account and its remaining benefits will be permanently lost.</label><button id="delete" disabled>Delete account permanently</button></section>
<p id="status" role="status" aria-live="polite">''' + ("Verify the Google identity used for your account. No new game account will be created." if configured else "Account deletion requires Google verification. Verification is currently unavailable.") + '''</p>
<script src="/privacy/deletion.js" defer></script>''', allow_popups=True)
