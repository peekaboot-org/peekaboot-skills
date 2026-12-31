package com.example.shop;

import java.time.Duration;
import java.util.concurrent.atomic.AtomicBoolean;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.client.RestClient;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

@RestController
class ReportController {

    // Above Peekaboot's 1000 ms slow-trace threshold, so the route gets a slow trace.
    private static final Duration MONTHLY_REPORT_TIME = Duration.ofMillis(1100);

    private final AtomicBoolean cached = new AtomicBoolean();
    private final RestClient restClient;

    ReportController(RestClient.Builder restClientBuilder) {
        this.restClient = restClientBuilder.build();
    }

    // Slow once and fast after, so the route has a slow and a fast trace to compare.
    @GetMapping("/reports/monthly")
    String monthly() throws InterruptedException {
        if (!cached.getAndSet(true)) {
            Thread.sleep(MONTHLY_REPORT_TIME);
        }
        // A call to another system, so the span tree has a span that names its target.
        restClient.get().uri(ServletUriComponentsBuilder.fromCurrentContextPath().path("/reports/ping").toUriString()).retrieve().toBodilessEntity();
        return "monthly report";
    }

    @GetMapping("/reports/ping")
    String ping() {
        return "pong";
    }
}
