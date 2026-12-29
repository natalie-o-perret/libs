package anonymize

import (
	"encoding/hex"
	"fmt"
	"io"
	"regexp"
	"strings"
)

var uuidPattern = regexp.MustCompile(`(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)

func hexIdentifier(s string) bool {
	if len(s) < 16 {
		return false
	}
	for i := range len(s) {
		c := s[i]
		if c >= '0' && c <= '9' || c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F' {
			continue
		}
		return false
	}
	return true
}

func (a *identifierAnonymizer) string(value string, force bool) (string, error) {
	if value == "" {
		return value, nil
	}
	var generate func(string) (string, error)
	switch {
	case len(value) == 36 && uuidPattern.MatchString(value):
		generate = a.randomUUID
	case hexIdentifier(value):
		generate = a.randomHex
	case force:
		generate = a.randomLike
	default:
		return value, nil
	}
	// Check eligibility before reusing a forced field's replacement.
	if previous, ok := a.text[value]; ok {
		return previous, nil
	}
	replacement, err := generate(value)
	if err != nil {
		return "", err
	}
	if a.text == nil {
		a.text = make(map[string]string)
	}
	a.text[value] = replacement
	return replacement, nil
}

func (a *identifierAnonymizer) mapped(key string, generate func() (string, error)) (string, error) {
	if replacement, ok := a.replacements[key]; ok {
		return replacement, nil
	}
	replacement, err := generate()
	if err != nil {
		return "", err
	}
	a.replacements[key] = replacement
	return replacement, nil
}

func (a *identifierAnonymizer) randomUUID(original string) (string, error) {
	data := make([]byte, 16)
	if _, err := io.ReadFull(a.random, data); err != nil {
		return "", fmt.Errorf("anonymize: generate UUID: %w", err)
	}
	data[6] = data[6]&0x0f | 0x40
	data[8] = data[8]&0x3f | 0x80
	encoded := hex.EncodeToString(data)
	result := encoded[:8] + "-" + encoded[8:12] + "-" + encoded[12:16] + "-" + encoded[16:20] + "-" + encoded[20:]
	if original == strings.ToUpper(original) {
		result = strings.ToUpper(result)
	}
	return result, nil
}

func (a *identifierAnonymizer) randomHex(original string) (string, error) {
	result := make([]byte, len(original))
	const digits = "0123456789abcdef"
	// Sixteen divides 256, so every low nibble is uniform. Read all
	// the bytes together and reuse the buffer for the encoded result.
	if _, err := io.ReadFull(a.random, result); err != nil {
		return "", fmt.Errorf("anonymize: generate hexadecimal value: %w", err)
	}
	for i, value := range result {
		result[i] = digits[value&0x0f]
		if original[i] >= 'A' && original[i] <= 'F' && result[i] >= 'a' {
			result[i] -= 'a' - 'A'
		}
	}
	return string(result), nil
}
