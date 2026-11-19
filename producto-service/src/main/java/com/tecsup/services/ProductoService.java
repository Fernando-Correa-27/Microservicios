package com.tecsup.services;

import com.tecsup.dto.CategoriaDTO;
import com.tecsup.dto.ProductoDTO;
import com.tecsup.exception.ResourceNotFoundException;
import com.tecsup.model.Producto;
import com.tecsup.repository.ProductoRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
public class ProductoService {

    private final ProductoRepository repo;
    private final CategoriaCircuitService categoriaCircuitService;

    public ProductoService(ProductoRepository repo, CategoriaCircuitService categoriaCircuitService) {
        this.repo = repo;
        this.categoriaCircuitService = categoriaCircuitService;
    }

    /**
     * Lecturas (GLAB-S14): la categoria se obtiene con Circuit Breaker,
     * Retry y Bulkhead a traves del bean separado. El fallback devuelve una
     * categoria temporal en lugar de romper el listado.
     */
    @Transactional(readOnly = true)
    public List<Producto> listar() {
        List<Producto> productos = repo.findAll();
        productos.forEach(producto -> producto.setCategoria(
                categoriaCircuitService.obtenerCategoria(producto.getCategoriaId())));
        return productos;
    }

    @Transactional(readOnly = true)
    public Producto obtener(Long id) {
        Producto producto = repo.findById(id).orElseThrow(
                () -> new ResourceNotFoundException("Producto no encontrado con id: " + id));
        producto.setCategoria(categoriaCircuitService.obtenerCategoria(producto.getCategoriaId()));
        return producto;
    }

    /**
     * IMPORTANTE (correccion a la guia): se valida la categoria ANTES de guardar.
     * La escritura usa el metodo SIN fallback: si la categoria no existe se
     * mantiene el 404 y si el servicio esta caido se devuelve 503 controlado.
     */
    @Transactional
    public Producto guardar(ProductoDTO dto) {
        CategoriaDTO categoria = categoriaCircuitService.validarCategoria(dto.getCategoriaId());
        Producto producto = new Producto();
        aplicar(producto, dto);
        Producto guardado = repo.save(producto);
        guardado.setCategoria(categoria);
        return guardado;
    }

    @Transactional
    public Producto actualizar(Long id, ProductoDTO dto) {
        Producto existente = repo.findById(id).orElseThrow(
                () -> new ResourceNotFoundException("Producto no encontrado con id: " + id));
        CategoriaDTO categoria = categoriaCircuitService.validarCategoria(dto.getCategoriaId());
        aplicar(existente, dto);
        Producto guardado = repo.save(existente);
        guardado.setCategoria(categoria);
        return guardado;
    }

    @Transactional
    public void eliminar(Long id) {
        Producto producto = repo.findById(id).orElseThrow(
                () -> new ResourceNotFoundException("Producto no encontrado con id: " + id));
        repo.delete(producto);
    }

    private void aplicar(Producto producto, ProductoDTO dto) {
        producto.setNombre(dto.getNombre());
        producto.setPrecio(dto.getPrecio());
        producto.setStock(dto.getStock());
        producto.setCategoriaId(dto.getCategoriaId());
    }
}
