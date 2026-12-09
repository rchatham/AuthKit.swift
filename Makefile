# AuthKit.swift Makefile
# Cross-platform testing and build commands

.PHONY: help test test-linux test-linux-clean build clean

help:
	@echo "AuthKit.swift - Available commands:"
	@echo ""
	@echo "  make test            - Run tests locally (macOS)"
	@echo "  make test-linux      - Run tests in Docker (Linux)"
	@echo "  make test-linux-clean - Run tests in Docker with fresh build"
	@echo "  make build           - Build all packages"
	@echo "  make clean           - Clean build artifacts"
	@echo ""

# Run tests locally (macOS)
test:
	swift test --parallel
	cd Server && swift test --parallel

# Run tests in Docker (Linux) with BuildKit for faster builds
test-linux:
	DOCKER_BUILDKIT=1 COMPOSE_DOCKER_CLI_BUILD=1 docker compose -f docker-compose.test.yml up --build --abort-on-container-exit
	docker compose -f docker-compose.test.yml down

# Run tests in Docker with no cache (fresh build)
test-linux-clean:
	DOCKER_BUILDKIT=1 COMPOSE_DOCKER_CLI_BUILD=1 docker compose -f docker-compose.test.yml build --no-cache
	DOCKER_BUILDKIT=1 COMPOSE_DOCKER_CLI_BUILD=1 docker compose -f docker-compose.test.yml up --abort-on-container-exit
	docker compose -f docker-compose.test.yml down

# Build all packages
build:
	swift build
	cd Server && swift build

# Clean build artifacts
clean:
	swift package clean
	cd Server && swift package clean
	docker compose -f docker-compose.test.yml down --rmi local --volumes 2>/dev/null || true
