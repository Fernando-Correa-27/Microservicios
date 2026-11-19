package com.tecsup.services;

import com.tecsup.client.CategoriaClient;
import com.tecsup.dto.CategoriaDTO;
import io.github.resilience4j.bulkhead.annotation.Bulkhead;
import io.github.resilience4j.circuitbreaker.annotation.CircuitBreaker;
import io.github.resilience4j.retry.annotation.Retry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * GLAB-S14 - Bean separado para que las anotaciones AOP de Resilience4j
 * se apliquen (una llamada dentro de la misma clase no pasa por el proxy).
 *
 * Orden real de aspectos en Resilience4j:
 *   Retry -> CircuitBreaker -> Bulkhead -> metodo
 *
 * El fallback se declara SOLO en la anotacion mas externa. Si estuviera en
 * todas, la interna convertiria el error en una respuesta normal y el Retry
 * exterior nunca veria la excepcion.
 */
@Service
public class CategoriaCircuitService {

    private static final Logger log = LoggerFactory.getLogger(CategoriaCircuitService.class);

    private final CategoriaClient categoriaClient;

    public CategoriaCircuitService(CategoriaClient categoriaClient) {
        this.categoriaClient = categoriaClient;
    }

    /**
     * Lecturas: devuelve una categoria temporal si el servicio remoto falla.
     */
    @Retry(name = "categoriaRetry", fallbackMethod = "categoriaFallback")
    @CircuitBreaker(name = "categoriaService")
    @Bulkhead(name = "categoriaBulkhead")
    public CategoriaDTO obtenerCategoria(Long id) {
        log.info("Llamando a categoria-service...");
        return categoriaClient.obtenerCategoria(id);
    }

    /**
     * Escrituras: SIN fallback. La validacion de existencia no puede falsearse
     * con una categoria temporal porque se guardaria una referencia invalida.
     * Un 404 sigue siendo 404; una caida termina en 503 (GlobalExceptionHandler).
     */
    @Retry(name = "categoriaRetry")
    @CircuitBreaker(name = "categoriaService")
    public CategoriaDTO validarCategoria(Long id) {
        log.info("Validando categoria-service (escritura)...");
        return categoriaClient.obtenerCategoria(id);
    }

    /**
     * Fallback de lectura. La firma debe ser la original + la excepcion.
     */
    public CategoriaDTO categoriaFallback(Long id, Exception ex) {
        log.warn("Circuit Breaker activado: {}", ex.toString());
        log.warn("Fallback ejecutado");
        CategoriaDTO dto = new CategoriaDTO();
        dto.setId(id);
        dto.setNombre("Categoría temporal no disponible");
        return dto;
    }
}
