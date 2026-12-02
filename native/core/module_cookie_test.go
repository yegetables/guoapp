package core

import (
	"net/http/cookiejar"
	"net/url"
	"testing"
)

func TestModuleCookieJar(t *testing.T) {
	jar, err := cookiejar.New(nil)
	if err != nil {
		t.Fatal(err)
	}
	provider := &jsProvider{jar: jar}
	address, _ := url.Parse("https://api.example.com/list")
	provider.storeCookies(address, map[string][]string{"Set-Cookie": {"sid=abc; Path=/"}})
	request := jsFetchRequest{URL: address.String(), Headers: map[string]string{}}
	provider.applyCookies(&request, address)
	if request.Headers["Cookie"] != "sid=abc" {
		t.Fatalf("cookie = %q", request.Headers["Cookie"])
	}
	omit := jsFetchRequest{URL: address.String(), Headers: map[string]string{}, Credentials: "omit"}
	provider.applyCookies(&omit, address)
	if omit.Headers["Cookie"] != "" {
		t.Fatalf("credentials omit 不应带 cookie: %q", omit.Headers["Cookie"])
	}
}
