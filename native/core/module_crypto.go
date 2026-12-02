package core

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/md5"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/sha512"
	"errors"
	"hash"
	"strings"
)

func moduleHash(name string) (func() hash.Hash, error) {
	switch strings.ToLower(strings.TrimSpace(name)) {
	case "md5":
		return md5.New, nil
	case "sha1":
		return sha1.New, nil
	case "sha256":
		return sha256.New, nil
	case "sha512":
		return sha512.New, nil
	}
	return nil, errors.New("不支持的摘要算法")
}

func moduleHMAC(algorithm string, key, data []byte) ([]byte, error) {
	factory, err := moduleHash(algorithm)
	if err != nil {
		return nil, err
	}
	mac := hmac.New(factory, key)
	mac.Write(data)
	return mac.Sum(nil), nil
}

func modulePKCS7Pad(data []byte, size int, padding string) []byte {
	if strings.EqualFold(strings.TrimSpace(padding), "none") {
		return data
	}
	count := size - len(data)%size
	out := make([]byte, len(data)+count)
	copy(out, data)
	for index := len(data); index < len(out); index++ {
		out[index] = byte(count)
	}
	return out
}

func modulePKCS7Unpad(data []byte, size int, padding string) ([]byte, error) {
	if strings.EqualFold(strings.TrimSpace(padding), "none") {
		return data, nil
	}
	if len(data) == 0 || len(data)%size != 0 {
		return nil, errors.New("AES 密文长度无效")
	}
	count := int(data[len(data)-1])
	if count == 0 || count > size || count > len(data) {
		return nil, errors.New("AES 填充无效")
	}
	return data[:len(data)-count], nil
}

func moduleAES(mode string, key, iv, aad, data []byte, padding string, encrypt bool) ([]byte, error) {
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, errors.New("AES 密钥长度无效")
	}
	size := block.BlockSize()
	switch strings.ToLower(strings.TrimSpace(mode)) {
	case "cbc":
		if len(iv) != size {
			return nil, errors.New("AES IV 长度无效")
		}
		if encrypt {
			padded := modulePKCS7Pad(data, size, padding)
			out := make([]byte, len(padded))
			cipher.NewCBCEncrypter(block, iv).CryptBlocks(out, padded)
			return out, nil
		}
		if len(data) == 0 || len(data)%size != 0 {
			return nil, errors.New("AES 密文长度无效")
		}
		out := make([]byte, len(data))
		cipher.NewCBCDecrypter(block, iv).CryptBlocks(out, data)
		return modulePKCS7Unpad(out, size, padding)
	case "ecb":
		if encrypt {
			padded := modulePKCS7Pad(data, size, padding)
			out := make([]byte, len(padded))
			for offset := 0; offset < len(padded); offset += size {
				block.Encrypt(out[offset:offset+size], padded[offset:offset+size])
			}
			return out, nil
		}
		if len(data) == 0 || len(data)%size != 0 {
			return nil, errors.New("AES 密文长度无效")
		}
		out := make([]byte, len(data))
		for offset := 0; offset < len(data); offset += size {
			block.Decrypt(out[offset:offset+size], data[offset:offset+size])
		}
		return modulePKCS7Unpad(out, size, padding)
	case "ctr":
		if len(iv) != size {
			return nil, errors.New("AES IV 长度无效")
		}
		out := make([]byte, len(data))
		cipher.NewCTR(block, iv).XORKeyStream(out, data)
		return out, nil
	case "gcm":
		aead, err := cipher.NewGCM(block)
		if err != nil {
			return nil, err
		}
		if len(iv) != aead.NonceSize() {
			return nil, errors.New("AES-GCM 随机数长度无效")
		}
		if encrypt {
			return aead.Seal(nil, iv, data, aad), nil
		}
		return aead.Open(nil, iv, data, aad)
	}
	return nil, errors.New("不支持的 AES 模式")
}
