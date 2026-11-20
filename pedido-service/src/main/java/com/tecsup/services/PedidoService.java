package com.tecsup.services;

import com.tecsup.dto.ClienteDTO;
import com.tecsup.dto.PedidoDTO;
import com.tecsup.dto.PedidoResponseDTO;
import com.tecsup.dto.ProductoDTO;
import com.tecsup.exception.ConflictException;
import com.tecsup.exception.ResourceNotFoundException;
import com.tecsup.model.Pedido;
import com.tecsup.repository.PedidoRepository;
import feign.FeignException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

@Service
public class PedidoService {

    private final PedidoRepository repository;
    private final ClienteCircuitService clienteCircuitService;
    private final ProductoCircuitService productoCircuitService;

    public PedidoService(PedidoRepository repository,
                         ClienteCircuitService clienteCircuitService,
                         ProductoCircuitService productoCircuitService) {
        this.repository = repository;
        this.clienteCircuitService = clienteCircuitService;
        this.productoCircuitService = productoCircuitService;
    }

    /**
     * Lectura completa. Si un cliente o producto remoto falla, el Circuit
     * Breaker devuelve un dato temporal y el listado sigue respondiendo.
     *
     * GLAB-S14 (mejora): antes se hacia una llamada por pedido a cliente y a
     * producto (2N). Ahora se cachea por id dentro de la peticion, de modo que
     * varios pedidos del mismo cliente/producto reutilizan la respuesta.
     */
    @Transactional(readOnly = true)
    public List<PedidoResponseDTO> listar() {
        Map<Long, ClienteDTO> clientes = new HashMap<>();
        Map<Long, ProductoDTO> productos = new HashMap<>();
        return repository.findAll().stream()
                .map(pedido -> toResponse(pedido,
                        clientes.computeIfAbsent(pedido.getClienteId(),
                                clienteCircuitService::obtenerCliente),
                        productos.computeIfAbsent(pedido.getProductoId(),
                                productoCircuitService::obtenerProducto)))
                .toList();
    }

    /**
     * Lectura de un pedido: usa los metodos con fallback.
     */
    @Transactional(readOnly = true)
    public PedidoResponseDTO obtener(Long id) {
        Pedido pedido = repository.findById(id).orElseThrow(
                () -> new ResourceNotFoundException("Pedido no encontrado con id: " + id));
        return toResponseTolerante(pedido);
    }

    /**
     * Escritura: valida cliente y producto ANTES de guardar (correccion a la
     * guia) y SIN fallback. Un 404 sigue siendo 404 y una caida termina en 503,
     * de modo que nunca se guarda un pedido con referencias sin validar.
     */
    @Transactional
    public PedidoResponseDTO guardar(PedidoDTO dto) {
        ClienteDTO cliente = validarClienteRemoto(dto.getClienteId());
        ProductoDTO producto = validarProductoRemoto(dto.getProductoId());

        Pedido pedido = new Pedido();
        pedido.setClienteId(dto.getClienteId());
        pedido.setProductoId(dto.getProductoId());
        pedido.setCantidad(dto.getCantidad());
        pedido.setEstado(Pedido.PENDIENTE);
        Pedido guardado = repository.save(pedido);

        return toResponse(guardado, cliente, producto);
    }

    @Transactional
    public PedidoResponseDTO anular(Long id) {
        return cambiarEstado(id, Pedido.ANULADO);
    }

    @Transactional
    public PedidoResponseDTO atender(Long id) {
        return cambiarEstado(id, Pedido.ATENDIDO);
    }

    /**
     * Transiciones validas: PENDIENTE -> ATENDIDO | ANULADO.
     * ATENDIDO y ANULADO son terminales.
     */
    private PedidoResponseDTO cambiarEstado(Long id, String nuevoEstado) {
        Pedido pedido = repository.findById(id).orElseThrow(
                () -> new ResourceNotFoundException("Pedido no encontrado con id: " + id));

        if (!Pedido.PENDIENTE.equals(pedido.getEstado())) {
            throw new ConflictException("Transicion no permitida: " + pedido.getEstado()
                    + " -> " + nuevoEstado + ". Solo un pedido PENDIENTE puede cambiar de estado");
        }

        pedido.setEstado(nuevoEstado);
        // La escritura valida las referencias sin fallback: si falla, la
        // transaccion se revierte y el cliente recibe 404/503.
        return toResponse(repository.save(pedido));
    }

    private PedidoResponseDTO toResponse(Pedido pedido) {
        return toResponse(pedido,
                validarClienteRemoto(pedido.getClienteId()),
                validarProductoRemoto(pedido.getProductoId()));
    }

    private PedidoResponseDTO toResponseTolerante(Pedido pedido) {
        return toResponse(pedido,
                clienteCircuitService.obtenerCliente(pedido.getClienteId()),
                productoCircuitService.obtenerProducto(pedido.getProductoId()));
    }

    private PedidoResponseDTO toResponse(Pedido pedido, ClienteDTO cliente, ProductoDTO producto) {
        PedidoResponseDTO dto = new PedidoResponseDTO();
        dto.setId(pedido.getIdPedido());
        dto.setCantidad(pedido.getCantidad());
        dto.setEstado(pedido.getEstado());
        dto.setCliente(cliente);
        dto.setProducto(producto);
        return dto;
    }

    private ClienteDTO validarClienteRemoto(Long id) {
        try {
            return clienteCircuitService.validarCliente(id);
        } catch (FeignException.NotFound ex) {
            throw new ResourceNotFoundException("Cliente no encontrado con id: " + id);
        }
    }

    private ProductoDTO validarProductoRemoto(Long id) {
        try {
            return productoCircuitService.validarProducto(id);
        } catch (FeignException.NotFound ex) {
            throw new ResourceNotFoundException("Producto no encontrado con id: " + id);
        }
    }
}
