package com.tecsup.client;

import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.RestClient;

import java.time.Duration;

/**
 * GLAB-S14 (mejora) - Fabrica de RestClient con timeouts explicitos.
 *
 * Sin timeouts, una llamada a medico-service o paciente-service podia quedar
 * bloqueada indefinidamente y agotar los hilos de Tomcat. Se replica el
 * criterio de los servicios con Feign: conexion corta y lectura acotada.
 */
final class RestClientFactory {

    private static final Duration CONNECT_TIMEOUT = Duration.ofSeconds(2);
    private static final Duration READ_TIMEOUT = Duration.ofSeconds(5);

    private RestClientFactory() {
    }

    static RestClient create(String baseUrl) {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(CONNECT_TIMEOUT);
        factory.setReadTimeout(READ_TIMEOUT);
        return RestClient.builder()
                .baseUrl(baseUrl)
                .requestFactory(factory)
                .build();
    }
}
