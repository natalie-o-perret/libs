// The same operation described for the static generators in case 02.
package main

import (
	"net/http"

	"github.com/natalie-o-perret/libs/go/api-docs/openapi"
)

type Status struct {
	Name string `json:"name"`
}

// @Summary Service status
// @Success 200 {object} Status
// @Router /status [get]
func status(_ *http.Request) (*Status, error) { return &Status{Name: "healthy"}, nil }

// @title Service
// @version 1
func main() {
	api := openapi.New(openapi.Info{Title: "Service", Version: "1"})
	openapi.GET[Status](api, "/status", status, openapi.Summary("Service status"))
}
