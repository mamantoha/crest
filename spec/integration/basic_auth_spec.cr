require "../spec_helper"

describe Crest do
  describe "Basic Auth" do
    context Crest::Request do
      it "should be unsuccessful without credentials" do
        expect_raises Crest::RequestFailed, "HTTP status code 401" do
          Crest::Request.execute(:get, "#{TEST_SERVER_URL}/secret", user: "root", password: "qwerty")
        end
      end

      it "should be successful with valid credentials" do
        response = Crest::Request.execute(:get, "#{TEST_SERVER_URL}/secret", user: "username", password: "password")
        (response.status_code).should eq(200)
        (response.body).should eq("Authorized")
      end

      it "should not accumulate authorization headers when reusing a request" do
        request = Crest::Request.new(
          :get,
          "#{TEST_SERVER_URL}/get",
          user: "username",
          password: "password",
          close_connection: false
        )

        request.execute
        response = request.execute

        authorization = "Basic #{Base64.strict_encode("username:password")}"
        request.headers.get("Authorization").should eq([authorization])
        JSON.parse(response.body)["headers"]["Authorization"].should eq(authorization)
      ensure
        request.try(&.close)
      end

      it "should be successful in the initializer block" do
        request = Crest::Request.new(:get, "#{TEST_SERVER_URL}/secret") do |req|
          req.user = "username"
          req.password = "password"
        end

        response = request.execute

        (response.status_code).should eq(200)
        (response.body).should eq("Authorized")
      end

      it "should set basic auth in requets initiliazer block" do
        request = Crest::Request.new(:get, "#{TEST_SERVER_URL}/secret") do |req|
          req.user = "username"
          req.password = "password"
        end

        response = request.execute

        (response.status_code).should eq(200)
        (response.body).should eq("Authorized")
      end

      it "should be successful with valid credentials on redirect" do
        response = Crest::Request.execute(:get, "#{TEST_SERVER_URL}/redirect_to_secret", user: "username", password: "password")
        (response.status_code).should eq(200)
        (response.body).should eq("Authorized")
        (response.history.size).should eq(1)
        (response.history.first.url).should eq("#{TEST_SERVER_URL}/redirect_to_secret")
        (response.history.first.status_code).should eq(302)
      end

      it "should be unsuccessful with invalid credentials" do
        expect_raises Crest::RequestFailed, "HTTP status code 401" do
          Crest::Request.execute(:get, "#{TEST_SERVER_URL}/secret", user: "root", password: "qwerty")
        end
      end

      it "should be unsuccessful with invalid credentials on redirect" do
        expect_raises Crest::RequestFailed, "HTTP status code 401" do
          Crest::Request.execute(:get, "#{TEST_SERVER_URL}/redirect_to_secret", user: "root", password: "qwerty")
        end
      end

      it "should not forward credentials on cross-origin redirect" do
        response = Crest::Request.execute(:get, "#{TEST_SERVER_URL}/redirect_to_other_origin", user: "username", password: "password")

        response.status_code.should eq(200)
        response.body.should eq("")
        response.url.should eq("#{ALT_TEST_SERVER_URL}/auth-header")
      end
    end

    context Crest do
      it "should be successful with valid credentials" do
        response = Crest.get("#{TEST_SERVER_URL}/secret", user: "username", password: "password")
        (response.status_code).should eq(200)
        (response.body).should eq("Authorized")
      end
    end

    context Crest::Resource do
      it "should be successful with valid credentials" do
        resource = Crest::Resource.new("#{TEST_SERVER_URL}/secret", user: "username", password: "password")
        response = resource.get
        (response.status_code).should eq(200)
        (response.body).should eq("Authorized")
      end
    end
  end
end
