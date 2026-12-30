package com.library.filter;

import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.PatternLayout;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.OutputStreamAppender;
import ch.qos.logback.core.encoder.LayoutWrappingEncoder;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.*;

class OperationalFilterTest {
    private final OperationalFilter filter = new OperationalFilter();
    private final Logger logger = (Logger) LoggerFactory.getLogger(OperationalFilter.class);
    private final ByteArrayOutputStream logBytes = new ByteArrayOutputStream();
    private OutputStreamAppender<ILoggingEvent> appender;

    @BeforeEach void captureCorrelatedLogs() {
        PatternLayout layout = new PatternLayout();
        layout.setContext(logger.getLoggerContext());
        layout.setPattern("request_id=%X{requestId:-none} %msg%n");
        layout.start();
        LayoutWrappingEncoder<ILoggingEvent> encoder = new LayoutWrappingEncoder<>();
        encoder.setContext(logger.getLoggerContext());
        encoder.setLayout(layout);
        appender = new OutputStreamAppender<>();
        appender.setContext(logger.getLoggerContext());
        appender.setName("OperationalFilterTest");
        appender.setEncoder(encoder);
        appender.setOutputStream(logBytes);
        appender.start();
        logger.addAppender(appender);
    }

    @AfterEach void removeLogCaptureAndClearMdc() {
        logger.detachAppender(appender);
        appender.stop();
        MDC.clear();
    }

    @Test void everyRequestGetsUniqueResponseAndLogIdsWhileMdcIsClearedAfterward() throws Exception {
        List<String> idsSeenByApplication = new ArrayList<>();
        for (int i = 0; i < 2; i++) {
            Map<String, String> headers = new HashMap<>();
            HttpServletRequest request = request();
            HttpServletResponse response = response(headers);
            filter.doFilter(request, response, (req, res) -> {
                String id = MDC.get("requestId");
                assertNotNull(id);
                assertEquals(id, headers.get("X-Request-ID"));
                idsSeenByApplication.add(id);
            });
            assertNull(MDC.get("requestId"), "request MDC must not leak to a reused worker thread");
        }

        assertEquals(2, idsSeenByApplication.size());
        assertNotEquals(idsSeenByApplication.get(0), idsSeenByApplication.get(1));
        idsSeenByApplication.forEach(id -> assertDoesNotThrow(() -> UUID.fromString(id)));
        String output = logBytes.toString(StandardCharsets.UTF_8);
        idsSeenByApplication.forEach(id -> assertTrue(output.contains("request_id=" + id), output));
        assertDoesNotContainSecrets(output);
        assertTrue(logbackPattern().contains("request_id=%X{requestId:-none}"));
    }

    @Test void exceptionPathLogsCorrelationButNotExceptionMessageAndClearsMdc() {
        Map<String, String> headers = new HashMap<>();
        HttpServletResponse response = response(headers);
        ServletException failure = new ServletException("password=private session=private csrf=private");
        assertThrows(ServletException.class, () -> filter.doFilter(request(), response, (req, res) -> {
            assertEquals(headers.get("X-Request-ID"), MDC.get("requestId"));
            throw failure;
        }));

        assertNull(MDC.get("requestId"));
        String output = logBytes.toString(StandardCharsets.UTF_8);
        assertTrue(output.contains("request_id=" + headers.get("X-Request-ID")), output);
        assertTrue(output.contains("exception_type=\"ServletException\""), output);
        assertDoesNotContainSecrets(output);
    }

    private static HttpServletRequest request() {
        return proxy(HttpServletRequest.class, (method, args) -> switch (method.getName()) {
            case "getMethod" -> "GET";
            case "getRequestURI" -> "/app/books";
            case "getQueryString" -> "password=query-secret&csrfToken=query-secret&session=query-secret";
            case "getHeader" -> "Authorization".equalsIgnoreCase((String) args[0])
                ? "Bearer credential-secret" : "client-supplied-request-id-must-be-ignored";
            case "getCookies" -> new Cookie[]{new Cookie("JSESSIONID", "session-secret")};
            case "isSecure" -> true;
            default -> defaultValue(method.getReturnType());
        });
    }

    private static HttpServletResponse response(Map<String, String> headers) {
        int[] status = {HttpServletResponse.SC_OK};
        return proxy(HttpServletResponse.class, (method, args) -> switch (method.getName()) {
            case "setHeader", "addHeader" -> { headers.put((String) args[0], (String) args[1]); yield null; }
            case "getHeader" -> headers.get(args[0]);
            case "getStatus" -> status[0];
            case "setStatus" -> { status[0] = (int) args[0]; yield null; }
            default -> defaultValue(method.getReturnType());
        });
    }

    @SuppressWarnings("unchecked")
    private static <T> T proxy(Class<T> type, Invocation invocation) {
        return (T) Proxy.newProxyInstance(type.getClassLoader(), new Class<?>[]{type},
            (instance, method, args) -> invocation.invoke(method, args));
    }

    private static Object defaultValue(Class<?> type) {
        if (!type.isPrimitive()) return null;
        if (type == boolean.class) return false;
        if (type == char.class) return '\0';
        if (type == byte.class) return (byte) 0;
        if (type == short.class) return (short) 0;
        if (type == int.class) return 0;
        if (type == long.class) return 0L;
        if (type == float.class) return 0f;
        if (type == double.class) return 0d;
        return null;
    }

    private static String logbackPattern() throws IOException {
        try (var input = OperationalFilterTest.class.getResourceAsStream("/logback.xml")) {
            assertNotNull(input);
            return new String(input.readAllBytes(), StandardCharsets.UTF_8);
        }
    }

    private static void assertDoesNotContainSecrets(String output) {
        assertFalse(output.contains("query-secret"), output);
        assertFalse(output.contains("client-supplied-request-id"), output);
        assertFalse(output.contains("credential-secret"), output);
        assertFalse(output.contains("session-secret"), output);
        assertFalse(output.contains("password=private"), output);
        assertFalse(output.contains("session=private"), output);
        assertFalse(output.contains("csrf=private"), output);
    }

    @FunctionalInterface private interface Invocation {
        Object invoke(java.lang.reflect.Method method, Object[] args) throws Throwable;
    }
}
