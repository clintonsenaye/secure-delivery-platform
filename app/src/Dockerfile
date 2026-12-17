# Builds the demo app in two stages, so the final image holds only the app.

# Stage 1: build the app
FROM golang:1.27-alpine AS build

WORKDIR /src

# Download packages first, so that later builds are faster.
COPY go.mod go.sum ./
RUN go mod download

COPY main.go ./

# Version details, shown by the app at /version
ARG VERSION=dev
ARG GIT_COMMIT=unknown
ARG BUILD_TIME=unknown

# CGO_ENABLED=0 makes one file that needs nothing else to run.
RUN CGO_ENABLED=0 GOOS=linux go build \
      -trimpath \
      -ldflags="-s -w \
        -X main.version=${VERSION} \
        -X main.gitCommit=${GIT_COMMIT} \
        -X main.buildTime=${BUILD_TIME}" \
      -o /out/demo-app .

# Stage 2: the final image. It has no shell or package manager, so an attacker
# has no tools to use.
FROM gcr.io/distroless/static-debian12:nonroot

# Labels that record which code the image came from
ARG VERSION=dev
ARG GIT_COMMIT=unknown
ARG BUILD_TIME=unknown
LABEL org.opencontainers.image.title="demo-app" \
      org.opencontainers.image.description="Deliberately boring demo service for the secure-delivery-platform" \
      org.opencontainers.image.source="https://github.com/clintonsenaye/secure-delivery-platform" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${GIT_COMMIT}" \
      org.opencontainers.image.created="${BUILD_TIME}" \
      org.opencontainers.image.licenses="MIT"

COPY --from=build /out/demo-app /demo-app

# The port the app listens on
EXPOSE 8080

# Run as an ordinary user, not root.
USER 65532:65532

ENTRYPOINT ["/demo-app"]
