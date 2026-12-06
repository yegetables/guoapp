package core

import (
	"bytes"
	"encoding/hex"
	"testing"
)

func TestModuleHMAC(t *testing.T) {
	sum, err := moduleHMAC("sha256", []byte("key"), []byte("The quick brown fox jumps over the lazy dog"))
	if err != nil {
		t.Fatal(err)
	}
	want := "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8"
	if hex.EncodeToString(sum) != want {
		t.Fatalf("hmac = %x", sum)
	}
}

func TestModuleAESRoundTrip(t *testing.T) {
	key := []byte("0123456789abcdef")
	iv := []byte("abcdef0123456789")
	nonce := []byte("012345678901")
	plain := []byte("hello hpp crypto 你好")
	cases := []struct {
		mode    string
		iv      []byte
		aad     []byte
		padding string
	}{
		{"cbc", iv, nil, "pkcs7"},
		{"cbc", iv, nil, "none"},
		{"ecb", nil, nil, "pkcs7"},
		{"ctr", iv, nil, ""},
		{"gcm", nonce, []byte("aad"), ""},
	}
	for _, item := range cases {
		data := plain
		if item.mode == "cbc" && item.padding == "none" {
			data = []byte("1234567890123456")
		}
		sealed, err := moduleAES(item.mode, key, item.iv, item.aad, data, item.padding, true)
		if err != nil {
			t.Fatalf("%s 加密失败: %v", item.mode, err)
		}
		opened, err := moduleAES(item.mode, key, item.iv, item.aad, sealed, item.padding, false)
		if err != nil {
			t.Fatalf("%s 解密失败: %v", item.mode, err)
		}
		if !bytes.Equal(opened, data) {
			t.Fatalf("%s 解密结果不一致: %q", item.mode, opened)
		}
	}
}

func TestModuleAESRejectsBadKey(t *testing.T) {
	if _, err := moduleAES("cbc", []byte("short"), []byte("0123456789abcdef"), nil, []byte("x"), "pkcs7", true); err == nil {
		t.Fatal("短密钥应报错")
	}
}
