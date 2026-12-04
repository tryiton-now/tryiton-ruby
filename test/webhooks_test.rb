# frozen_string_literal: true

require_relative "test_helper"

# Runs the shared webhook verification cases (test/fixtures/webhook-cases.json,
# generated from tryiton/backend/api-contract/webhook-cases.json) against
# Tryiton.verify_webhook.
class WebhooksTest < Minitest::Test
  FIXTURE = JSON.parse(File.read(File.expand_path("fixtures/webhook-cases.json", __dir__), encoding: "utf-8"))

  def test_error_name_matches_contract
    assert_equal FIXTURE["errorName"], Tryiton::WEBHOOK_VERIFICATION_FAILED
  end

  FIXTURE["cases"].each_with_index do |c, i|
    define_method("test_contract_#{i}_#{c["name"].gsub(/\W+/, "_")}") do
      now = Time.at(c["now"])
      if c["expect"] == "event"
        assert_equal c["event"], Tryiton.verify_webhook(c["payload"], c["headers"], c["secret"], now: now)
      else
        error = assert_raises(Tryiton::Error) { Tryiton.verify_webhook(c["payload"], c["headers"], c["secret"], now: now) }
        assert_equal FIXTURE["errorName"], error.error_name
        assert_nil error.status
      end
    end
  end

  def test_binary_body_and_rack_env_headers
    c = FIXTURE["cases"].first
    env = c["headers"].to_h { |name, value| ["HTTP_#{name.upcase.tr("-", "_")}", value] }
    event = Tryiton.verify_webhook(c["payload"].b, env, c["secret"], now: Time.at(c["now"]))
    assert_equal c["event"], event
  end

  def test_tolerance_seconds
    c = FIXTURE["cases"].first
    assert_raises(Tryiton::Error) do
      Tryiton.verify_webhook(c["payload"], c["headers"], c["secret"], now: Time.at(c["now"] + 120), tolerance_seconds: 60)
    end
  end
end
