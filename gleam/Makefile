PACKAGES := gleam-protocols/irc gleam-protocols/ftp gleam-protocols/sftp gleam-protocols/torrent gleam-sql gleam-data gleam-media

.PHONY: check lint typecheck test

check: lint typecheck test

lint:
	@set -e; for package in $(PACKAGES); do (cd "$$package" && gleam format --check src test); done

typecheck:
	@set -e; for package in $(PACKAGES); do (cd "$$package" && gleam check); done

test:
	@set -e; for package in $(PACKAGES); do (cd "$$package" && gleam test); done
	@cd gleam-protocols/irc && python3 test/cli_loopback.py
	@cd gleam-protocols/irc && python3 -B test/tls_restart.py
	@cd gleam-protocols/irc && python3 -B test/networks.py
	@cd gleam-protocols/sftp && python3 test/openssh_loopback.py

.PHONY: package
package:
	@set -e; for package in $(PACKAGES); do (cd "$$package" && gleam export hex-tarball && python3 "$(CURDIR)/scripts/check_archive.py"); done
