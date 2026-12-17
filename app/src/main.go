// A small web service used to demonstrate the platform.
//
// /         greeting and version
// /healthz  health check
// /version  which code built this app
// /metrics  numbers for Prometheus
package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"sync"
	"syscall"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promauto"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

// Filled in when the app is built. See the Dockerfile.
var (
	version   = "dev"
	gitCommit = "unknown"
	buildTime = "unknown"
)

var (
	httpRequests = promauto.NewCounterVec(prometheus.CounterOpts{
		Name: "demo_app_http_requests_total",
		Help: "Total HTTP requests, by path, method and response status.",
	}, []string{"path", "method", "status"})

	httpDuration = promauto.NewHistogramVec(prometheus.HistogramOpts{
		Name:    "demo_app_http_request_duration_seconds",
		Help:    "HTTP request duration in seconds, by path.",
		Buckets: prometheus.DefBuckets,
	}, []string{"path"})

	buildInfo = promauto.NewGaugeVec(prometheus.GaugeOpts{
		Name: "demo_app_build_info",
		Help: "Build provenance as labels. The value is always 1.",
	}, []string{"version", "git_commit", "build_time"})
)

// binarySHA256 returns the fingerprint of the running program. It is worked out
// once, then reused.
var binarySHA256 = sync.OnceValue(func() string {
	f, err := os.Open("/proc/self/exe")
	if err != nil {
		return "unavailable: " + err.Error()
	}
	defer f.Close()

	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return "unavailable: " + err.Error()
	}
	return "sha256:" + hex.EncodeToString(h.Sum(nil))
})

// env reads an environment variable, or returns the fallback if it is not set.
func env(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

// instrument counts and times every response.
func instrument(path string, next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		rec := &statusRecorder{ResponseWriter: w, status: http.StatusOK}

		next(rec, r)

		httpDuration.WithLabelValues(path).Observe(time.Since(start).Seconds())
		httpRequests.WithLabelValues(path, r.Method, strconv.Itoa(rec.status)).Inc()
	}
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(code int) {
	r.status = code
	r.ResponseWriter.WriteHeader(code)
}

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stdout, nil))

	var (
		addr     = ":" + env("PORT", "8080")
		greeting = env("GREETING", "hello")
		podName  = env("POD_NAME", "unknown")
		nodeName = env("NODE_NAME", "unknown")
		podNS    = env("POD_NAMESPACE", "unknown")
	)

	buildInfo.WithLabelValues(version, gitCommit, buildTime).Set(1)

	mux := http.NewServeMux()

	// The pod name shows when a new pod has taken over.
	mux.HandleFunc("/", instrument("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		fmt.Fprintf(w, "%s\n\nversion %s\ncommit  %s\npod     %s\nnode    %s\n",
			greeting, version, gitCommit, podName, nodeName)
	}))

	mux.HandleFunc("/healthz", instrument("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		fmt.Fprintln(w, "ok")
	}))

	// IMAGE_REF and IMAGE_DIGEST are set in the Deployment.
	mux.HandleFunc("/version", instrument("/version", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		enc := json.NewEncoder(w)
		enc.SetIndent("", "  ")
		_ = enc.Encode(map[string]string{
			"version":       version,
			"git_commit":    gitCommit,
			"build_time":    buildTime,
			"binary_sha256": binarySHA256(),
			"image":         env("IMAGE_REF", "unset"),
			"image_digest":  env("IMAGE_DIGEST", "unset: chapter 2 side-loads the image into kind, see docs/architecture.md"),
			"pod":           podName,
			"namespace":     podNS,
			"node":          nodeName,
		})
	}))

	// Not counted, so that reading the metrics does not change them.
	mux.Handle("/metrics", promhttp.Handler())

	srv := &http.Server{
		Addr:              addr,
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	// When asked to stop, finish open requests first.
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGTERM, syscall.SIGINT)

	go func() {
		log.Info("listening",
			"addr", addr, "version", version, "commit", gitCommit, "pod", podName)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Error("server failed", "error", err)
			os.Exit(1)
		}
	}()

	<-stop
	log.Info("shutting down")

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	if err := srv.Shutdown(ctx); err != nil {
		log.Error("shutdown failed", "error", err)
		os.Exit(1)
	}
	log.Info("stopped")
}
