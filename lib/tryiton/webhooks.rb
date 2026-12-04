# frozen_string_literal: true

require "json"
require "openssl"

module Tryiton
  # `error_name` of the Tryiton::Error that verify_webhook raises.
  WEBHOOK_VERIFICATION_FAILED = "WebhookVerificationFailed"

  # Verifies webhook requests from TryItOn: Standard Webhooks signatures
  # (webhook-id, webhook-timestamp, webhook-signature), HMAC-SHA256 with your
  # whsec_ signing secret.
  module Webhooks
    SECRET_PREFIX = "whsec_"
    DEFAULT_TOLERANCE_SECONDS = 300

    module_function

    def verify(payload, headers, secret, tolerance_seconds: DEFAULT_TOLERANCE_SECONDS, now: Time.now)
      id = header(headers, "webhook-id")
      timestamp = header(headers, "webhook-timestamp")
      signatures = header(headers, "webhook-signature")
      raise failure("Missing webhook-id, webhook-timestamp or webhook-signature header.") if [id, timestamp, signatures].any? { |v| v.nil? || v.empty? }
      raise failure("webhook-timestamp is not a Unix time in seconds.") unless timestamp.match?(/\A\d+\z/)
      raise failure("webhook-timestamp is too far from the current time.") if (now.to_i - timestamp.to_i).abs > tolerance_seconds

      key = base64_decode(secret.start_with?(SECRET_PREFIX) ? secret[SECRET_PREFIX.length..] : secret)
      raise failure("The signing secret is not a valid whsec_ secret.") if key.nil? || key.empty?

      body = payload.b
      expected = OpenSSL::HMAC.digest("SHA256", key, "#{id}.#{timestamp}.".b + body)
      signed = signatures.split(" ").any? do |entry|
        version, signature = entry.split(",", 2)
        given = version == "v1" && signature ? base64_decode(signature) : nil
        given && secure_compare(given, expected)
      end
      raise failure("No webhook signature matches the signing secret.") unless signed

      begin
        JSON.parse(body.dup.force_encoding(Encoding::UTF_8))
      rescue JSON::ParserError
        raise failure("The webhook body is not valid JSON.")
      end
    end

    # Any key case, and the Rack env spelling (HTTP_WEBHOOK_ID) too.
    def header(headers, name)
      headers.each do |key, value|
        normalized = key.to_s.downcase
        normalized = normalized.delete_prefix("http_").tr("_", "-") if normalized.start_with?("http_")
        return value.is_a?(Array) ? value.join(" ") : value.to_s if normalized == name
      end
      nil
    end

    def base64_decode(value)
      value.unpack1("m0")
    rescue ArgumentError
      nil
    end

    # Constant time for equal lengths; OpenSSL.fixed_length_secure_compare needs Ruby 3.
    def secure_compare(given, expected)
      return false unless given.bytesize == expected.bytesize

      given.bytes.zip(expected.bytes).reduce(0) { |acc, (a, b)| acc | (a ^ b) }.zero?
    end

    def failure(message)
      Error.new(message, status: nil, error_name: WEBHOOK_VERIFICATION_FAILED)
    end

    private_class_method :header, :base64_decode, :secure_compare, :failure
  end

  # Checks that a webhook request came from TryItOn and returns its event as a
  # Hash with String keys. Pass the raw body exactly as it arrived
  # (`request.body.read`): parsing the JSON and serializing it again changes the
  # bytes and breaks the signature. `headers` may be any Hash, including a Rack
  # env. During a secret rotation the request carries one signature per secret;
  # any match passes.
  #
  # Raises Tryiton::Error with error_name "WebhookVerificationFailed" when the
  # headers are missing, the timestamp is more than tolerance_seconds from now,
  # no signature matches, or the body isn't JSON. Answer such a request with 400.
  def self.verify_webhook(payload, headers, secret, tolerance_seconds: Webhooks::DEFAULT_TOLERANCE_SECONDS, now: Time.now)
    Webhooks.verify(payload, headers, secret, tolerance_seconds: tolerance_seconds, now: now)
  end
end
