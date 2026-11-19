package com.tecsup.services;

import com.tecsup.client.ProductoClient;
import com.tecsup.dto.ProductoDTO;
import io.github.resilience4j.bulkhead.annotation.Bulkhead;
import io.github.resilience4j.circuitbreaker.annotation.CircuitBreaker;
import io.github.resilience4j.retry.annotation.Retry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * GLAB-S14 - Circuit Breaker / Retry / Bulkhead para la llamada
 * pedido-service -> producto-service (el consumidor real es pedido).
 */
@Service
public class ProductoCircuitService {

    private static final Logger log = LoggerFactory.getLogger(ProductoCircuitService.class);

    private final ProductoClient productoClient;

    public ProductoCircuitService(ProductoClient productoClient) {
        this.productoClient = productoClient;
    }

    /**
     * Lecturas: fallback con dato temporal.
     */
    @Retry(name = "productoRetry", fallbackMethod = "productoFallback")
    @CircuitBreaker(name = "productoService")
    @Bulkhead(name = "productoBulkhead")
    public ProductoDTO obtenerProducto(Long id) {
        log.info("Llamando a producto-service...");
        return productoClient.obtenerProducto(id);
    }

    /**
     * Escrituras: sin fallback; 404 sigue siendo 404 y caida termina en 503.
     */
    @Retry(name = "productoRetry")
    @CircuitBreaker(name = "productoService")
    public ProductoDTO validarProducto(Long id) {
        log.info("Validando producto-service (escritura)...");
        return productoClient.obtenerProducto(id);
    }

    public ProductoDTO productoFallback(Long id, Exception ex) {
        log.warn("Circuit Breaker activado: {}", ex.toString());
        log.warn("Fallback ejecutado (producto)");
        ProductoDTO dto = new ProductoDTO();
        dto.setId(id);
        dto.setNombre("Producto temporal no disponible");
        return dto;
    }
}
