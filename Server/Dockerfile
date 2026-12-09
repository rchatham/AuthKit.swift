# ================================
# Build image
# ================================
FROM swift:6.0-jammy AS build

# Install OS updates
RUN export DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
    && apt-get -q update \
    && apt-get -q dist-upgrade -y \
    && apt-get install -y libssl-dev libcurl4-openssl-dev \
    && rm -rf /var/lib/apt/lists/*

# Set up a build area. Keep the repo directory name as AuthKit.swift so the
# Server package's local dependency identity matches Package.swift.
WORKDIR /AuthKit.swift

# Resolve the server package separately from the root AuthKit package.
COPY ./Package.* ./
COPY ./Server/Package.* ./Server/
RUN swift package --package-path ./Server resolve

# Copy entire repo into container
COPY . .

# Build only the Vapor server product, with optimizations
RUN swift build --package-path /AuthKit.swift/Server -c release --product vapor-server --static-swift-stdlib

# Switch to the staging area
WORKDIR /staging

# Copy main executable to staging area
RUN cp "$(swift build --package-path /AuthKit.swift/Server -c release --product vapor-server --show-bin-path)/vapor-server" ./

# Copy any resources from the Server package if the directories exist.
# Ensure that by default, neither the directory nor any of its contents are writable.
RUN [ -d /AuthKit.swift/Server/Public ] && { mv /AuthKit.swift/Server/Public ./Public && chmod -R a-w ./Public; } || true
RUN [ -d /AuthKit.swift/Server/Resources ] && { mv /AuthKit.swift/Server/Resources ./Resources && chmod -R a-w ./Resources; } || true

# ================================
# Run image
# ================================
FROM ubuntu:jammy

# Install OS updates and dependencies
RUN export DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
    && apt-get -q update \
    && apt-get -q dist-upgrade -y \
    && apt-get -q install -y \
      ca-certificates \
      curl \
      libcurl4 \
      libssl3 \
      libxml2 \
      tzdata \
    && rm -r /var/lib/apt/lists/*

# Create a vapor user and group with /app as its home directory
RUN useradd --user-group --create-home --system --skel /dev/null --home-dir /app vapor

# Switch to the new home directory
WORKDIR /app

# Copy built executable and any staged resources from builder
COPY --from=build --chown=vapor:vapor /staging /app

# Ensure all further commands run as the vapor user
USER vapor:vapor

# Let Docker bind to port 8080
EXPOSE 8080

# Start the Vapor service when the image is run
ENTRYPOINT ["./vapor-server"]
CMD ["serve", "--env", "production", "--hostname", "0.0.0.0", "--port", "8080"]