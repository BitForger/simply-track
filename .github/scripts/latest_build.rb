require "base64"
require "json"
require "net/http"
require "openssl"

BUNDLE_ID = "dev.bitforger.simplytrack"

def token
  key = OpenSSL::PKey::EC.new(ENV.fetch("ASC_KEY_P8"))
  now = Time.now.to_i
  header = { alg: "ES256", kid: ENV.fetch("ASC_KEY_ID"), typ: "JWT" }
  claims = { iss: ENV.fetch("ASC_ISSUER_ID"), iat: now, exp: now + 600, aud: "appstoreconnect-v1" }
  unsigned = [header, claims].map { |part| Base64.urlsafe_encode64(part.to_json, padding: false) }.join(".")
  signature = OpenSSL::ASN1.decode(key.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest(unsigned)))
  bare = signature.value.map { |number| [number.value.to_s(16).rjust(64, "0")].pack("H*") }.join
  "#{unsigned}.#{Base64.urlsafe_encode64(bare, padding: false)}"
end

def get(path, query)
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  uri.query = URI.encode_www_form(query)
  request = Net::HTTP::Get.new(uri, "Authorization" => "Bearer #{token}")
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
  abort "App Store Connect said #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)
  JSON.parse(response.body).fetch("data")
end

app = get("apps", "filter[bundleId]" => BUNDLE_ID).find { |found| found["attributes"]["bundleId"] == BUNDLE_ID }
abort "This key cannot see #{BUNDLE_ID} on App Store Connect" unless app

builds = get("builds", "filter[app]" => app["id"], "sort" => "-uploadedDate", "limit" => 200, "fields[builds]" => "version")
puts builds.map { |build| build["attributes"]["version"].to_i }.max || 1
