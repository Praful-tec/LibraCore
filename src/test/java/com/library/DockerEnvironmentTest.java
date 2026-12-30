package com.library;

import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.Test;
import org.testcontainers.DockerClientFactory;

/** Proves the Testcontainers Java client can reach Docker; CI makes this test mandatory. */
class DockerEnvironmentTest {
    @Test void dockerDaemonIsReachableWhenIntegrationTestsAreRequired() {
        try {
            DockerClientFactory.instance().client().pingCmd().exec();
        } catch (RuntimeException failure) {
            if (Boolean.getBoolean("testcontainers.required")) {
                throw new AssertionError("Docker CLI may work, but Testcontainers cannot reach the configured Docker daemon", failure);
            }
            Assumptions.assumeTrue(false, "Docker is unavailable; local MySQL Testcontainers cases are skipped by design");
        }
    }
}
