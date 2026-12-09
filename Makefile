SHELL := /bin/bash

.PHONY: test-gno test-cli test-web test-all build-cli dev-chain

test-gno:
	gno test -v ./gno/p/... ./gno/r/...

test-cli:
	cd cli && go test -v ./...

test-web:
	cd web && npm test -- --run

test-all: test-gno test-cli test-web

build-cli:
	cd cli && go build -o ../bin/taintctl ./cmd/taintctl

dev-chain:
	gnodev -root .
