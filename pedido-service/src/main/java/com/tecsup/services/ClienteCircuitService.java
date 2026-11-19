package com.tecsup.services;

import com.tecsup.client.ClienteClient;
import com.tecsup.dto.ClienteDTO;
import io.github.resilience4j.bulkhead.annotation.Bulkhead;
import io.github.resilience4j.circuitbreaker.annotation.CircuitBreaker;
import io.github.resilience4j.retry.annotation.Retry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * GLAB-S14 - Circuit Breaker / Retry / Bulkhead para la llamada
 * pedido-service -> cliente-service (el consumidor real es pedido).
 */
@Service
public class ClienteCircuitService {

    private static final Logger log = LoggerFactory.getLogger(ClienteCircuitService.class);

    private final ClienteClient clienteClient;

    public ClienteCircuitService(ClienteClient clienteClient) {
        this.clienteClient = clienteClient;
    }

    /**
     * Lecturas: fallback con dato temporal.
     */
    @Retry(name = "clienteRetry", fallbackMethod = "clienteFallback")
    @CircuitBreaker(name = "clienteService")
    @Bulkhead(name = "clienteBulkhead")
    public ClienteDTO obtenerCliente(Long id) {
        log.info("Llamando a cliente-service...");
        return clienteClient.obtenerCliente(id);
    }

    /**
     * Escrituras: sin fallback; 404 sigue siendo 404 y caida termina en 503.
     */
    @Retry(name = "clienteRetry")
    @CircuitBreaker(name = "clienteService")
    public ClienteDTO validarCliente(Long id) {
        log.info("Validando cliente-service (escritura)...");
        return clienteClient.obtenerCliente(id);
    }

    public ClienteDTO clienteFallback(Long id, Exception ex) {
        log.warn("Circuit Breaker activado: {}", ex.toString());
        log.warn("Fallback ejecutado (cliente)");
        ClienteDTO dto = new ClienteDTO();
        dto.setId(id);
        dto.setNombre("Cliente temporal no disponible");
        dto.setApellido("");
        return dto;
    }
}
