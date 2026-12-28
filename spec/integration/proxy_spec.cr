require "../spec_helper"

describe Crest do
  describe "With proxy server" do
    it "should make request" do
      with_proxy_server do |host, port, wants_close, methods|
        response = Crest.get("#{ProxySpecOrigin.url}/get", p_addr: host, p_port: port, tls: test_tls_context)
        (response.status_code).should eq(200)
        methods.should eq(["CONNECT"])
      ensure
        wants_close.send(nil)
      end
    end

    it "should redirect with proxy" do
      with_proxy_server do |host, port, wants_close, methods|
        response = Crest.get("#{ProxySpecOrigin.url}/redirect/1", p_addr: host, p_port: port, tls: test_tls_context)
        (response.status_code).should eq(200)
        (response.url).should eq("#{ProxySpecOrigin.url}/")
        (response.history.size).should eq(1)
        (response.history.first.url).should eq("#{ProxySpecOrigin.url}/redirect/1")
        (response.history.first.status_code).should eq(302)
        methods.should eq(["CONNECT", "CONNECT"])
      ensure
        wants_close.send(nil)
      end
    end
  end

  describe Crest::Request do
    it "should make request" do
      with_proxy_server do |host, port, wants_close, methods|
        request = Crest::Request.new(:get, "#{ProxySpecOrigin.url}/get", p_addr: host, p_port: port, tls: test_tls_context)
        response = request.execute
        (response.status_code).should eq(200)
        methods.should eq(["CONNECT"])
        # (response.body.chomp).should eq("{}")

      ensure
        wants_close.send(nil)
      end
    end
  end

  describe Crest::Resource do
    it "should make request" do
      with_proxy_server do |host, port, wants_close, methods|
        resource = Crest::Resource.new("#{ProxySpecOrigin.url}/get", p_addr: host, p_port: port, tls: test_tls_context)
        response = resource.get
        (response.status_code).should eq(200)
        methods.should eq(["CONNECT"])
      ensure
        wants_close.send(nil)
      end
    end

    it "should make suburl request" do
      with_proxy_server do |host, port, wants_close, methods|
        resource = Crest::Resource.new("#{ProxySpecOrigin.url}/", p_addr: host, p_port: port, tls: test_tls_context)
        response = resource["/get"].get
        (response.status_code).should eq(200)
        methods.should eq(["CONNECT"])
      ensure
        wants_close.send(nil)
      end
    end
  end
end
