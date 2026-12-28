// Package device defines the opt-in USER marker shared by IRC clients and bouncers.
package device

import (
	"errors"
	"strings"
)

const Prefix = "device-"

var ErrInvalid = errors.New("invalid device ID (use 1-32 ASCII letters, digits, underscores or hyphens)")

// Parse returns an empty ID for a legacy USER. The ID is a replay label,
// never authentication or an upstream account name.
func Parse(user string) (string, error) {
	id, marked := strings.CutPrefix(user, Prefix)
	if !marked {
		return "", nil
	}
	if len(id) == 0 || len(id) > 32 {
		return "", ErrInvalid
	}
	for _, c := range id {
		valid := c == '-' || c == '_' || c >= '0' && c <= '9' || c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z'
		if !valid {
			return "", ErrInvalid
		}
	}
	return id, nil
}
