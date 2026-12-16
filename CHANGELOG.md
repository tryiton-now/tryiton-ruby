# Changelog

All notable changes to the `tryiton` gem are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.9.0] - 2026-12-16

### Added

- Live `providers` now take `"primary"` and `"backup"`. With them, the connection carries `stream` (what the browser
  joins) and `failover` instead of the older stream keys. Send tryiton-live's `LIVE_PROVIDERS` (0.7+).

### Deprecated

- The connection's `vidu`, `ikawn` and `backup` keys, and the older `providers` codes. They still work: an integration
  that sends no `providers` or the older codes gets the response it was built for.

## [2.8.0] - 2026-12-16

Realtime editing (Aurele): a live camera stream steered by a text prompt.

### Added

- `start_live_session(prompt:, images:)`: start a realtime editing session instead of a try-on session. The start
  response carries `"edit"`, the first prompt as the device applies it.
- `upload_live_reference(image:)`: upload a reference image for prompts (`<Image1>`, `<Image2>`).
- `"realtimeEditing"` in `get_live_config`: the switch, price and limits of edit sessions.
- `"kind"` (`"garment"` | `"edit"`) and `"promptCount"` on live sessions.

## [2.7.0] - 2026-12-12

### Added

- `Tryiton::Error#code`: the API's optional, stable error code (for example `"OUT_OF_CREDITS"`), or `nil` when the
  response has none. Branch on it instead of the message, which the API may translate.

## [2.6.0] - 2026-12-05

Live try-on's new backup stream.

### Added

- Eight new haircut values: ButterflyCut, FrenchBob, LowTaperFade, MiddlePart, ModernMullet, SlickBack, TexturedCrop and WolfCut (42 in all).
- The start response's `connection` can hold `ikawn`: the backup stream's session, for the browser (pass it on as is).

### Changed

- Live try-on has a new primary stream and a new backup stream. With tryiton-live 0.5+, send
  `start_live_session(providers: ["vidu", "ikawn"])` (its `LIVE_PROVIDERS`): a session can start on the backup while the
  primary stream is down, and fails over to the other stream if one fails to connect. The server ignores codes it no
  longer serves, so an older `providers` list still starts on the primary stream.
- The primary stream needs a garment at start. Without `garment_id`, only the backup stream can start the session, so
  `providers` must include `"ikawn"`. Otherwise the start returns `503 LiveTryonUnavailable`.
- A `providers` list that holds only a retired code now acts like leaving `providers` out. It no longer turns the
  backup stream off.
- `connection["token"]` is always `nil` now. Browsers need tryiton-live 0.4 or later to play the primary stream, and 0.5
  or later for the backup stream and failover in both directions.
- `allowed_origin` is still accepted and checked, but it has no effect now: stream credentials are scoped to the
  session. It no longer locks anything.

## [2.5.2] - 2026-12-04

### Changed

- No code changes. Richer package keywords and description, and README diagrams for the job lifecycle and live try-on.

## [2.5.1] - 2026-12-04

### Changed

- README: a try-on hero image (shopper photo + product image to result) and the live try-on loop. No code changes.

## [2.5.0] - 2026-12-04

### Added

- `Tryiton.verify_webhook(payload, headers, secret, tolerance_seconds: 300, now: Time.now)`: checks that a webhook request came from TryItOn and returns the event
  (`tryon.completed`, `tryon.failed`, `webhook.test`). Verifies the Standard Webhooks signature with your
  `whsec_` secret, accepts either secret during a rotation and rejects timestamps more than 5 minutes off.
  Raises `Tryiton::Error` with `error_name` `"WebhookVerificationFailed"` otherwise. `Tryiton::WEBHOOK_VERIFICATION_FAILED` constant and RBS signatures.

## [2.4.0] - 2026-12-04

### Added

- `list_live_sessions(limit: nil, cursor: nil, status: nil, end_reason: nil, api_key_id: nil, refunded: nil)`: your
  API live sessions, newest first (`GET /live/sessions`). Returns `{ "sessions" => [...], "nextCursor" => ... }`;
  pass `"nextCursor"` as `cursor:` for the next page. New `live_session_page` RBS type.
- Live sessions gain `"apiKeyId"` (the key that started the session), `"refunded"` (the held credit was given back
  for a failed connect, or support refunded the session) and `"creditsRefunded"` (credits support refunded by hand).
  `"creditsCharged"` still shows what was charged.

## [2.3.0] - 2026-12-03

### Added

- `start_live_session(providers: [...])`: what the browser client can play, the primary stream included. Live sessions now
  have a backup stream by default: when the primary stream fails to connect, `tryiton-live` 0.4+ switches the same
  session to the backup (`"vidu"`). Send both streams to also start sessions on the backup while the primary
  stream is down, or the primary stream alone for no backup.
- The start response's `"connection"` can carry `"vidu"` (the RTC channel, backup stream only) and `"backup"` (`"vidu"` when
  the session can switch). `"token"` is `nil` on the backup stream.

## [2.2.0] - 2026-11-27

### Added

- `prepare_live_garment` takes optional overrides: `detail_images:` (up to 3 extra views that sharpen the
  description), `description:` (your item description, used in the generated prompt), `instructions:` (your own
  prompt, used verbatim) and `enhance_prompt:` (`false` keeps the prompt as-is; default `true`).
- `prepare_live_outfit(garment_ids:, instructions: nil, enhance_prompt: nil)` (`POST /live/outfits`): combine 2 or 3
  prepared garments into one outfit, returned in the garment shape. Its `"id"` works wherever a garment id does.
- Garment hashes gain `"prompt"`, `"enhancePrompt"` and `"items"` (an outfit's garment ids top to bottom, `nil` for a
  single garment); `"category"` can now also be `"outfit"`. The `live_garment` RBS record and the method signatures
  are updated to match.

### Deprecated

- The `mode:` and `moderation_level:` keys of `try_on_fashion`: the API ignores `mode` and validates `moderation_level` without applying it. Removed in 3.0.

## [2.1.0] - 2026-11-26

### Added

- Live (real-time webcam) try-on, server side: `get_live_config`, `prepare_live_garment`, `start_live_session`,
  `get_live_session` and `stop_live_session`. The browser streams with the `tryiton-live` npm package.
- Every request sends `User-Agent: tryiton-ruby/<version>` (also available as `Tryiton::Client::USER_AGENT`).
- RBS signatures for the public API in `sig/tryiton.rbs`, shipped with the gem, including record types for the
  response hashes (`Tryiton::status`, `credits`, `live_config`, `live_garment`, `live_session`, `live_session_start`).
- Optional `transport:` keyword on `Client.new` to replace the HTTP layer (retries, logging, proxies, test stubs).
  `Tryiton::NetHTTPTransport` is the default; `Tryiton::Request` and `Tryiton::Response` are the values it exchanges.
- Contract tests (Minitest) that run the shared TryItOn SDK cases, and GitHub Actions CI on Ruby 2.7 to 3.3 plus
  `rbs validate`.

### Fixed

- API errors now carry the backend's `error.name` and `error.message` from the `{ ok: false, error: { ... } }`
  envelope. Before, `message` was `"HTTP 4xx"` and `error_name` was the whole error Hash. Legacy top-level
  `error`/`message` strings are still read.
- `wait_for_result` now raises with the failed job's own reason. `GET /status` reports it as a plain string, which
  was ignored, so the message was always `"Try-on failed."`. `error_name` stays `"ProcessingError"`.
- Job and session ids are escaped with `%20` for spaces instead of `+`, which the server would read as a literal plus.
- A JSON body that isn't an object (e.g. an array) no longer raises `NoMethodError`.
- The `timeout:` given to `Client.new` now also bounds opening the connection, not only reads.

## [2.0.0] - 2026-07-14

### Changed

- **Breaking:** `try_on_clothes` is now `try_on_fashion` and calls `POST /tryon/fashion`, which covers clothing,
  footwear, eyewear, headwear, jewelry and accessories.

## [1.1.0] - 2026-07-14

### Added

- `region:` on `try_on_tattoo`: pin the design to a box `{ x:, y:, w:, h: }`, normalized 0-1 from the body image's
  top-left. With a region, `placement` only describes size and style.

## [1.0.0] - 2026-06-24

### Added

- `num_samples` (1-4) and `output_format` (`png`/`jpeg`) on clothes, hairstyle and tattoo try-on.

### Removed

- **Breaking:** the `seed`, `segmentation_free` and `garment_photo_type` parameters of clothes try-on.

## [0.1.0] - 2026-06-22

### Added

- Initial release: clothes, hairstyle and tattoo try-on, `get_status`, `wait_for_result`, `get_credits` and
  `Tryiton::Error`.

[Unreleased]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.7.0...HEAD
[2.7.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.6.0...v2.7.0
[2.6.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.5.2...v2.6.0
[2.5.2]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.5.1...v2.5.2
[2.5.1]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.5.0...v2.5.1
[2.5.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.4.0...v2.5.0
[2.4.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.3.0...v2.4.0
[2.3.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.2.0...v2.3.0
[2.2.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.1.0...v2.2.0
[2.1.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v1.1.0...v2.0.0
[1.1.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/tryiton-now/tryiton-ruby/compare/v0.1.0...v1.0.0
[0.1.0]: https://github.com/tryiton-now/tryiton-ruby/releases/tag/v0.1.0
