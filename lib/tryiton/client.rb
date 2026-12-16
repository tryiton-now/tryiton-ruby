# frozen_string_literal: true

require "json"
require "uri"
require_relative "version"
require_relative "transport"

module Tryiton
  # Raised for API-level errors and runtime (job) failures.
  #
  #   status      - HTTP status code, or nil for a runtime job failure.
  #   error_name  - the API error name, e.g. "OutOfCredits" / "ProcessingError".
  #   code        - the API's stable error code, e.g. "OUT_OF_CREDITS", or nil when the response has none.
  #                 Optional on the wire and the same in every language: branch on it, not on the message,
  #                 which may be translated.
  class Error < StandardError
    attr_reader :status, :error_name, :code

    def initialize(message, status: nil, error_name: nil, code: nil)
      super(message)
      @status = status
      @error_name = error_name
      @code = code
    end
  end

  # Supported `haircut` values for hairstyle try-on.
  HAIRCUTS = %w[
    Afro BobCut BowlCut BoxBraids ButterflyCut BuzzCut Chignon CombOver
    CornrowBraids CurlyBob CurlyShag DoubleBun Dreadlocks FauxHawk FishtailBraid
    FrenchBob LongCurly LongHairTiedUp LongHimeCut LongStraight LongTwintails
    LongWavy LongWavyCurtainBangs LowTaperFade ManBun MessyTousled MiddlePart
    ModernMullet PixieCut Pompadour Ponytail ShortCurlyPixie ShortTwintails
    ShoulderLengthHair SlickBack Spiky TexturedCrop TexturedFringe TwinBraids Updo
    WavyShag WolfCut
  ].freeze

  # Client for the TryItOn virtual try-on API.
  #
  #   client = Tryiton::Client.new(api_key: ENV["TRYITON_API_KEY"])
  #   job_id = client.try_on_fashion(
  #     model_image: "https://example.com/model.jpg",
  #     garment_image: "https://example.com/tshirt.jpg",
  #     category: "clothing", subcategory: "tops"
  #   )
  #   urls = client.wait_for_result(job_id)
  #
  # See https://docs.tryiton.now
  class Client
    DEFAULT_BASE_URL = "https://tryiton.now/api/v1"
    USER_AGENT = "tryiton-ruby/#{VERSION}"

    # +timeout+ (seconds) applies to connecting and to each read.
    # +transport+ replaces the HTTP layer: any object whose +call(request)+
    # takes a Tryiton::Request and returns something with +status+ and +body+
    # (see Tryiton::NetHTTPTransport). +timeout+ is ignored when it's given.
    def initialize(api_key:, base_url: DEFAULT_BASE_URL, timeout: 60, transport: nil)
      raise Error.new("An api_key is required.", error_name: "ConfigError") if api_key.nil? || api_key.empty?

      @api_key = api_key
      @base_url = base_url.sub(%r{/+\z}, "")
      @transport = transport || NetHTTPTransport.new(timeout: timeout)
    end

    # Put a garment or accessory on a person. Returns the job id.
    # Keys: model_image (required), garment_image (required), category,
    # subcategory, num_samples (1-4), output_format ("png"/"jpeg").
    #
    # Deprecated keys: +mode+ is ignored by the API, and +moderation_level+ is
    # validated but has no effect. Both will be removed in 3.0.
    def try_on_fashion(**params)
      request(:post, "/tryon/fashion", params)["jobId"]
    end

    # Restyle a person's hair. Returns the job id.
    # Keys: face_image (required), haircut (required), hair_color,
    # num_samples (1-4), output_format ("png"/"jpeg").
    def try_on_hairstyle(**params)
      request(:post, "/tryon/hairstyle", params)["jobId"]
    end

    # Ink a design onto skin. Returns the job id.
    # Keys: body_image (required), design_image (required), placement, region,
    # num_samples (1-4), output_format ("png"/"jpeg").
    #
    # +region+ is { x:, y:, w:, h: } normalized 0-1 from the top-left, each side
    # >= 0.06; with it, +placement+ only describes size/style.
    def try_on_tattoo(**params)
      request(:post, "/tryon/tattoo", params)["jobId"]
    end

    # Fetch the current status of a job.
    # Returns { "status" => ..., "output" => [...], "error" => ... }.
    def get_status(job_id)
      data = request(:get, "/status/#{escape_segment(job_id)}")
      { "status" => data["status"] || "processing", "output" => data["output"] || [], "error" => data["error"] }
    end

    # Fetch your current credit balance.
    def get_credits
      request(:get, "/credits")["credits"]
    end

    # -- Live (real-time webcam) try-on ---------------------------------------
    # Server side only. The end user's browser streams with the `tryiton-live`
    # npm package, using the response of start_live_session (session-scoped
    # credentials; never your API key).

    # Live try-on availability and pricing for your account.
    # Returns { "enabled", "secondsPerCredit", "maxSeconds", "minCredits",
    # "maxConcurrentSessions", "realtimeEditing" }. "realtimeEditing" is the
    # switch, price and limits of realtime editing (start_live_session with a
    # +prompt+): { "enabled", "secondsPerCredit", "maxSeconds", "minCredits",
    # "maxConcurrentSessions", "maxPromptLength", "maxImages",
    # "minSecondsBetweenPrompts" }.
    def get_live_config
      request(:get, "/live/config").reject { |k, _| k == "ok" }
    end

    # Prepare a garment for live try-on. Do it once per product, ahead of time
    # (e.g. at catalog sync): it's cached per image and category, so starting a
    # session or switching garments later is instant. Passing +category+ is
    # recommended; omit it to let it be detected. Optional overrides:
    #   detail_images  - up to 3 extra views (URLs or data URLs); they only
    #                    sharpen the description.
    #   description    - your item description (max 200), used in the generated prompt.
    #   instructions   - your own prompt (max 1000), used verbatim instead.
    #   enhance_prompt - false keeps the prompt as-is (default true).
    # Returns { "id", "category", "subcategory", "description", "prompt",
    # "enhancePrompt", "items", "createdAt" }.
    def prepare_live_garment(garment_image:, category: nil, subcategory: nil, detail_images: nil, description: nil,
                             instructions: nil, enhance_prompt: nil)
      body = {
        garment_image: garment_image, category: category, subcategory: subcategory, detail_images: detail_images,
        description: description, instructions: instructions, enhance_prompt: enhance_prompt,
      }
      request(:post, "/live/garments", body)["garment"]
    end

    # Prepare an outfit: 2 or 3 prepared garment ids (e.g. a top, trousers and
    # shoes) worn together. Cached per set of garments and overrides, in any
    # order. +instructions+ replaces the generated outfit prompt (the items' own
    # instructions don't carry over); +enhance_prompt+ false keeps it as-is.
    # Returns the outfit in the garment shape, with "category" "outfit" and
    # "items" (the garment ids, top to bottom). Its "id" works wherever a
    # garment id does (start_live_session, the browser's switchGarment).
    def prepare_live_outfit(garment_ids:, instructions: nil, enhance_prompt: nil)
      body = { garment_ids: garment_ids, instructions: instructions, enhance_prompt: enhance_prompt }
      request(:post, "/live/outfits", body)["outfit"]
    end

    # Upload a reference image for realtime editing prompts. Free. The same
    # image again returns the same reference; one unused for 30 days is deleted.
    #   image - URL or base64 data URL of the image: a cap, a pair of
    #           sunglasses, a background. Images that show nudity are refused.
    # Returns { "id", "width", "height", "createdAt" } ("width" and "height"
    # may be nil). Name it in a prompt as <Image1> or <Image2> and pass its
    # "id" in start_live_session's +images+.
    def upload_live_reference(image:)
      request(:post, "/live/references", { image: image })["reference"]
    end

    # Start a live session for one end user. Holds the first credit.
    #   garment_id     - a prepared garment (or outfit) to start with. The
    #                    primary stream needs one. Without it, send providers
    #                    with "backup" so the backup stream can start the session.
    #                    Not with +prompt+.
    #   prompt         - realtime editing instead of a garment: what the stream
    #                    should change, e.g. "turn the background into a neon
    #                    city street". Checked first: a prompt that isn't
    #                    allowed fails with 422 PromptBlocked and holds nothing.
    #   images         - up to 2 reference ids from upload_live_reference, named
    #                    in +prompt+ as <Image1> and <Image2>. Only with +prompt+.
    #   max_seconds    - cap this session, 10..maxSeconds.
    #   end_user_id    - your id for the end user: one stream per end user, a
    #                    restart ends their previous one.
    #   allowed_origin - still accepted and checked, but it has no effect now:
    #                    stream credentials are scoped to the session. It locks
    #                    nothing.
    #   providers      - what the browser client can play. Send tryiton-live's
    #                    LIVE_PROVIDERS, ["primary", "backup"], with tryiton-live
    #                    0.7+: the session starts on the primary stream, or on
    #                    the backup while the primary is down, and can fail
    #                    over to the other. Left out: the session starts on the
    #                    primary stream only, but a 0.5+ browser can still move
    #                    it to the backup if the primary fails to connect.
    #                    Without garment_id, include "backup", or the start fails
    #                    with 503 LiveTryonUnavailable. Codes the server no
    #                    longer serves are ignored, so a list with only a
    #                    retired code acts like leaving providers out.
    # Returns the whole response body ("session", "clientSecret", "connection",
    # "secondsPerCredit", "maxSeconds", "secondsLeft", "garment", and "edit" for
    # a realtime editing session). Send it to the browser as-is; it streams with
    # connectLiveTryOn from `tryiton-live`.
    # In "connection", "token" is always nil. "stream" is what the browser joins
    # (pass it on as-is). "failover" is "backup" for a session on the primary
    # stream and nil for one that started on the backup stream (that session
    # can still fail over to the primary stream). Both come with providers
    # holding "primary" or "backup". Without providers, or with older codes, the
    # API answers the shape that integration was built for ("vidu", "ikawn" and
    # "backup", all deprecated).
    # "edit" is the first prompt as the device applies it: { "prompt",
    # "referenceImage", "appliedBy" }. "appliedBy" "server" (primary stream):
    # the stream already changed, the device does nothing. "device": the
    # browser hands "prompt" and "referenceImage" to its stream (tryiton-live
    # does).
    def start_live_session(garment_id: nil, prompt: nil, images: nil, max_seconds: nil, end_user_id: nil,
                           allowed_origin: nil, providers: nil)
      body = {
        garment_id: garment_id,
        prompt: prompt,
        images: images,
        max_seconds: max_seconds,
        end_user_id: end_user_id,
        allowed_origin: allowed_origin,
        providers: providers
      }
      request(:post, "/live/sessions", body)
    end

    # Status and usage of a live session.
    # Returns { "id", "status", "endReason", "seconds", "creditsCharged", ... }.
    # "kind" is "garment" (live try-on) or "edit" (realtime editing), absent on
    # sessions from before realtime editing; "promptCount" counts the prompts
    # sent to an edit session after its start.
    def get_live_session(session_id)
      request(:get, "/live/sessions/#{escape_segment(session_id)}")["session"]
    end

    # Your API live sessions, newest first, one page at a time. All filters are optional:
    #   limit      - sessions per page, 1-100 (the API defaults to 20).
    #   cursor     - the "nextCursor" of the previous page.
    #   status     - "active" or "ended".
    #   end_reason - e.g. "user", "error", "out_of_credits", "time_limit".
    #   api_key_id - only sessions started with that API key.
    #   refunded   - true: only refunded sessions (false doesn't filter).
    # Returns { "sessions" => [...], "nextCursor" => ... }. Pass "nextCursor" as
    # +cursor+ for the next (older) page; it is nil on the last one.
    def list_live_sessions(limit: nil, cursor: nil, status: nil, end_reason: nil, api_key_id: nil, refunded: nil)
      query = {
        "limit" => limit, "cursor" => cursor, "status" => status, "end_reason" => end_reason, "api_key_id" => api_key_id,
        # refunded=false doesn't filter, so only true is sent.
        "refunded" => refunded == true ? "true" : nil,
      }
      request(:get, "/live/sessions#{query_string(query)}").reject { |k, _| k == "ok" }
    end

    # End a live session from your server (e.g. the user left). Idempotent.
    # Returns the ended session.
    def stop_live_session(session_id)
      request(:post, "/live/sessions/#{escape_segment(session_id)}/stop", {})["session"]
    end

    # Poll a job until it completes, then return the output image URLs.
    # Raises Tryiton::Error if the job fails or the timeout is reached.
    def wait_for_result(job_id, poll_interval: 2.0, timeout: 120.0)
      deadline = monotonic + timeout
      loop do
        status = get_status(job_id)
        return status["output"] if status["status"] == "completed"

        raise job_error(status["error"]) if status["status"] == "failed"

        raise Error.new("Timed out waiting for job #{job_id}.", error_name: "Timeout") if monotonic > deadline

        sleep(poll_interval)
      end
    end

    private

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    # A path segment, percent-encoded (spaces as %20; "+" would reach the
    # server as a literal plus).
    def escape_segment(value)
      URI.encode_www_form_component(value.to_s).gsub("+", "%20")
    end

    # "?a=1&b=2" from the params that are set, keys sorted (the order every
    # TryItOn SDK sends), or "" when none is.
    def query_string(params)
      pairs = params.reject { |_, v| v.nil? }.sort.map { |k, v| [k, v.to_s] }
      pairs.empty? ? "" : "?#{URI.encode_www_form(pairs)}"
    end

    def request(method, path, body = nil)
      headers = { "Authorization" => "Bearer #{@api_key}", "User-Agent" => USER_AGENT }
      json = nil
      unless body.nil?
        headers["Content-Type"] = "application/json"
        json = JSON.generate(body.reject { |_, v| v.nil? })
      end
      http_method = method == :post ? "POST" : "GET"
      req = Request.new(http_method: http_method, url: "#{@base_url}#{path}", headers: headers, body: json)

      begin
        res = @transport.call(req)
      rescue Error
        raise
      rescue StandardError => e
        raise Error.new("Network error: #{e.message}", error_name: "NetworkError")
      end

      raw = res.body.to_s
      data =
        begin
          raw.empty? ? {} : JSON.parse(raw)
        rescue JSON::ParserError
          {}
        end

      data = {} unless data.is_a?(Hash)

      code = res.status.to_i
      raise api_error(data, code) unless (200..299).cover?(code)

      data
    end

    # GET /status returns a failed job's reason as a plain string; accept the
    # { "name", "message" } envelope shape too.
    def job_error(err)
      if err.is_a?(Hash)
        Error.new(err["message"] || "Try-on failed.", error_name: err["name"] || "ProcessingError")
      else
        message = err.is_a?(String) && !err.empty? ? err : "Try-on failed."
        Error.new(message, error_name: "ProcessingError")
      end
    end

    # API envelope: { "ok" => false, "error" => { "name", "message" } }. Older shapes put strings at the top level.
    def api_error(data, code)
      err = data["error"].is_a?(Hash) ? data["error"] : {}
      top_name = data["error"].is_a?(String) ? data["error"] : nil
      message = err["message"] || (data["message"].is_a?(String) ? data["message"] : nil) || "HTTP #{code}"
      error_code = err["code"].is_a?(String) ? err["code"] : nil
      Error.new(message, status: code, error_name: err["name"] || top_name, code: error_code)
    end
  end
end
