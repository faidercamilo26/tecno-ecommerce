-- Esquema de Base de Datos OLTP Tecno-Ecommerce
-- PostgreSQL 14+ con particionado, JSONB e indexación avanzada
-- Autor: Equipo Tecno-Ecommerce
-- Fecha: Septiembre 2025
-- Versión: 1.0

-- SUPUESTOS:
-- 1. PostgreSQL 14+ para particionado declarativo y funciones avanzadas de JSONB
-- 2. Extensión UUID para identificadores únicos en sistemas distribuidos
-- 3. Gestión de inventario multi-ubicación requerida
-- 4. Sistema transaccional de alto volumen con actualizaciones en tiempo real
-- 5. Soporte para clientes B2C y B2B
-- 6. Configuraciones personalizadas de PC y servicios de consultoría técnica
-- 7. Peso colombiano (COP) como moneda principal

-- Habilitar extensiones requeridas
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "btree_gin";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- =============================================================================
-- TABLAS DE GESTIÓN DE USUARIOS
-- =============================================================================

-- Tabla usuarios: Soporta tanto cuentas individuales como empresariales
CREATE TABLE usuarios (
    id_usuario UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    correo VARCHAR(255) UNIQUE NOT NULL,
    hash_contrasena VARCHAR(255) NOT NULL,
    primer_nombre VARCHAR(100) NOT NULL,
    apellidos VARCHAR(100) NOT NULL,
    telefono VARCHAR(20),
    fecha_nacimiento DATE,
    tipo_usuario VARCHAR(20) NOT NULL CHECK (tipo_usuario IN ('individual', 'empresa')),
    nombre_empresa VARCHAR(255),
    nit VARCHAR(50), -- NIT para empresas en Colombia
    activo BOOLEAN DEFAULT true,
    correo_verificado BOOLEAN DEFAULT false,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    ultimo_acceso TIMESTAMP WITH TIME ZONE,
    preferencias JSONB DEFAULT '{}', -- Preferencias del usuario, notificaciones, etc.
    
    -- Restricciones
    CONSTRAINT usuarios_campos_empresa_check 
        CHECK ((tipo_usuario = 'empresa' AND nombre_empresa IS NOT NULL AND nit IS NOT NULL) 
               OR (tipo_usuario = 'individual'))
);

-- Tabla direcciones: Soporta múltiples direcciones por usuario
CREATE TABLE direcciones (
    id_direccion UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario) ON DELETE CASCADE,
    tipo_direccion VARCHAR(20) NOT NULL CHECK (tipo_direccion IN ('facturacion', 'envio', 'ambas')),
    direccion VARCHAR(255) NOT NULL,
    ciudad VARCHAR(100) NOT NULL,
    departamento VARCHAR(100) NOT NULL,
    codigo_postal VARCHAR(20) NOT NULL,
    pais VARCHAR(50) NOT NULL DEFAULT 'Colombia',
    predeterminada BOOLEAN DEFAULT false,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- TABLAS DE CATÁLOGO DE PRODUCTOS
-- =============================================================================

-- Tabla categorías: Categorías jerárquicas de productos
CREATE TABLE categorias (
    id_categoria UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_categoria_padre UUID REFERENCES categorias(id_categoria),
    nombre VARCHAR(100) NOT NULL,
    descripcion TEXT,
    slug VARCHAR(100) UNIQUE NOT NULL,
    url_imagen VARCHAR(500),
    activa BOOLEAN DEFAULT true,
    orden INTEGER DEFAULT 0,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla proveedores: Gestión de vendedores
CREATE TABLE proveedores (
    id_proveedor UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nombre VARCHAR(255) NOT NULL,
    correo_contacto VARCHAR(255),
    telefono_contacto VARCHAR(20),
    direccion TEXT,
    nit VARCHAR(50),
    terminos_pago INTEGER DEFAULT 30, -- Días
    activo BOOLEAN DEFAULT true,
    calificacion DECIMAL(3,2) CHECK (calificacion >= 0 AND calificacion <= 5),
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla productos: Catálogo principal de productos
CREATE TABLE productos (
    id_producto UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    sku VARCHAR(100) UNIQUE NOT NULL,
    nombre VARCHAR(255) NOT NULL,
    descripcion TEXT,
    marca VARCHAR(100),
    id_categoria UUID REFERENCES categorias(id_categoria),
    id_proveedor UUID REFERENCES proveedores(id_proveedor),
    precio_base DECIMAL(12,2) NOT NULL CHECK (precio_base >= 0),
    precio_costo DECIMAL(12,2) CHECK (precio_costo >= 0),
    peso_kg DECIMAL(8,3),
    dimensiones JSONB, -- {largo, ancho, alto} en cm
    especificaciones JSONB, -- Especificaciones técnicas como pares clave-valor
    activo BOOLEAN DEFAULT true,
    es_digital BOOLEAN DEFAULT false,
    requiere_ensamblaje BOOLEAN DEFAULT false,
    meses_garantia INTEGER DEFAULT 12,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    
    -- Búsqueda de texto completo
    vector_busqueda tsvector GENERATED ALWAYS AS (
        to_tsvector('spanish', coalesce(nombre, '') || ' ' || coalesce(descripcion, '') || ' ' || coalesce(marca, ''))
    ) STORED
);

-- Tabla variantes de productos: Diferentes configuraciones del mismo producto
CREATE TABLE variantes_producto (
    id_variante UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_producto UUID NOT NULL REFERENCES productos(id_producto) ON DELETE CASCADE,
    sku VARCHAR(100) UNIQUE NOT NULL,
    nombre VARCHAR(255) NOT NULL,
    atributos JSONB NOT NULL, -- Color, tamaño, memoria, etc.
    ajuste_precio DECIMAL(12,2) DEFAULT 0,
    activa BOOLEAN DEFAULT true,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla imágenes de productos
CREATE TABLE imagenes_producto (
    id_imagen UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_producto UUID NOT NULL REFERENCES productos(id_producto) ON DELETE CASCADE,
    id_variante UUID REFERENCES variantes_producto(id_variante) ON DELETE CASCADE,
    url VARCHAR(500) NOT NULL,
    texto_alternativo VARCHAR(255),
    principal BOOLEAN DEFAULT false,
    orden INTEGER DEFAULT 0,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- TABLAS DE GESTIÓN DE INVENTARIO
-- =============================================================================

-- Tabla bodegas/ubicaciones: Soporte de inventario multi-ubicación
CREATE TABLE bodegas (
    id_bodega UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nombre VARCHAR(255) NOT NULL,
    direccion TEXT NOT NULL,
    ciudad VARCHAR(100) NOT NULL,
    departamento VARCHAR(100) NOT NULL,
    pais VARCHAR(50) NOT NULL DEFAULT 'Colombia',
    activa BOOLEAN DEFAULT true,
    tipo_bodega VARCHAR(50) NOT NULL CHECK (tipo_bodega IN ('principal', 'regional', 'punto_recogida')),
    capacidad_metros_cubicos DECIMAL(10,2),
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla inventario: Niveles de stock por producto por ubicación
CREATE TABLE inventario (
    id_inventario UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_producto UUID NOT NULL REFERENCES productos(id_producto),
    id_variante UUID REFERENCES variantes_producto(id_variante),
    id_bodega UUID NOT NULL REFERENCES bodegas(id_bodega),
    cantidad_disponible INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_disponible >= 0),
    cantidad_reservada INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_reservada >= 0),
    cantidad_danada INTEGER NOT NULL DEFAULT 0 CHECK (cantidad_danada >= 0),
    punto_reorden INTEGER DEFAULT 10,
    nivel_maximo_stock INTEGER DEFAULT 1000,
    ultimo_reabastecimiento TIMESTAMP WITH TIME ZONE,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    
    -- Asegurar combinación única por ubicación
    UNIQUE(id_producto, id_variante, id_bodega)
);

-- Tabla movimientos de inventario: Rastro de auditoría para cambios de stock
CREATE TABLE movimientos_inventario (
    id_movimiento UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_inventario UUID NOT NULL REFERENCES inventario(id_inventario),
    tipo_movimiento VARCHAR(50) NOT NULL CHECK (tipo_movimiento IN ('entrada', 'salida', 'transferencia', 'ajuste', 'dano', 'devolucion')),
    cantidad INTEGER NOT NULL,
    id_referencia UUID, -- ID de pedido, transferencia, etc.
    tipo_referencia VARCHAR(50), -- 'pedido', 'transferencia', 'ajuste'
    notas TEXT,
    realizado_por UUID REFERENCES usuarios(id_usuario),
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (fecha_creacion);

-- Crear particiones para movimientos de inventario (particiones mensuales)
CREATE TABLE movimientos_inventario_2025_t1 PARTITION OF movimientos_inventario
    FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');
CREATE TABLE movimientos_inventario_2025_t2 PARTITION OF movimientos_inventario
    FOR VALUES FROM ('2025-04-01') TO ('2025-07-01');
CREATE TABLE movimientos_inventario_2025_t3 PARTITION OF movimientos_inventario
    FOR VALUES FROM ('2025-07-01') TO ('2025-10-01');
CREATE TABLE movimientos_inventario_2025_t4 PARTITION OF movimientos_inventario
    FOR VALUES FROM ('2025-10-01') TO ('2026-01-01');

-- =============================================================================
-- TABLAS DE GESTIÓN DE PEDIDOS
-- =============================================================================

-- Tabla pedidos: Entidad principal de pedido (particionada por fecha para rendimiento)
CREATE TABLE pedidos (
    id_pedido UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    numero_pedido VARCHAR(50) UNIQUE NOT NULL,
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario),
    estado_pedido VARCHAR(50) NOT NULL DEFAULT 'pendiente' 
        CHECK (estado_pedido IN ('pendiente', 'confirmado', 'procesando', 'enviado', 'entregado', 'cancelado', 'devuelto')),
    tipo_pedido VARCHAR(50) NOT NULL DEFAULT 'estandar'
        CHECK (tipo_pedido IN ('estandar', 'pc_personalizado', 'consultoria')),
    subtotal DECIMAL(12,2) NOT NULL CHECK (subtotal >= 0),
    monto_impuesto DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (monto_impuesto >= 0),
    costo_envio DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (costo_envio >= 0),
    monto_descuento DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (monto_descuento >= 0),
    monto_total DECIMAL(12,2) NOT NULL CHECK (monto_total >= 0),
    moneda VARCHAR(3) DEFAULT 'COP',
    
    -- Direcciones (desnormalizadas para precisión histórica)
    direccion_facturacion JSONB NOT NULL,
    direccion_envio JSONB NOT NULL,
    
    -- Metadatos
    notas TEXT,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_confirmacion TIMESTAMP WITH TIME ZONE,
    fecha_envio TIMESTAMP WITH TIME ZONE,
    fecha_entrega TIMESTAMP WITH TIME ZONE
) PARTITION BY RANGE (fecha_creacion);

-- Crear particiones para pedidos (particiones mensuales para alto volumen)
CREATE TABLE pedidos_2025_01 PARTITION OF pedidos
    FOR VALUES FROM ('2025-01-01') TO ('2025-10-01');
CREATE TABLE pedidos_2025_02 PARTITION OF pedidos
    FOR VALUES FROM ('2025-02-01') TO ('2025-11-01');
CREATE TABLE pedidos_2025_03 PARTITION OF pedidos
    FOR VALUES FROM ('2025-03-01') TO ('2025-12-01');
CREATE TABLE pedidos_2025_04 PARTITION OF pedidos
    FOR VALUES FROM ('2025-04-01') TO ('2026-01-01');
CREATE TABLE pedidos_2025_05 PARTITION OF pedidos
    FOR VALUES FROM ('2025-05-01') TO ('2026-02-01');
CREATE TABLE pedidos_2025_06 PARTITION OF pedidos
    FOR VALUES FROM ('2025-06-01') TO ('2026-03-01');
CREATE TABLE pedidos_2025_07 PARTITION OF pedidos
    FOR VALUES FROM ('2025-07-01') TO ('2026-04-01');
CREATE TABLE pedidos_2025_08 PARTITION OF pedidos
    FOR VALUES FROM ('2025-08-01') TO ('2026-05-01');
CREATE TABLE pedidos_2025_09 PARTITION OF pedidos
    FOR VALUES FROM ('2025-09-01') TO ('2026-06-01');
CREATE TABLE pedidos_2025_10 PARTITION OF pedidos
    FOR VALUES FROM ('2025-10-01') TO ('2026-07-01');
CREATE TABLE pedidos_2025_11 PARTITION OF pedidos
    FOR VALUES FROM ('2025-11-01') TO ('2026-08-01');
CREATE TABLE pedidos_2025_12 PARTITION OF pedidos
    FOR VALUES FROM ('2025-12-01') TO ('2026-09-01');

-- Tabla elementos de pedido: Productos en cada pedido
CREATE TABLE elementos_pedido (
    id_elemento_pedido UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_pedido UUID NOT NULL REFERENCES pedidos(id_pedido) ON DELETE CASCADE,
    id_producto UUID NOT NULL REFERENCES productos(id_producto),
    id_variante UUID REFERENCES variantes_producto(id_variante),
    cantidad INTEGER NOT NULL CHECK (cantidad > 0),
    precio_unitario DECIMAL(12,2) NOT NULL CHECK (precio_unitario >= 0),
    precio_total DECIMAL(12,2) NOT NULL CHECK (precio_total >= 0),
    configuracion JSONB, -- Para construcciones personalizadas
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- TABLAS DE PC PERSONALIZADOS
-- =============================================================================

-- Tabla configuraciones PC: Construcciones prediseñadas y personalizadas
CREATE TABLE construcciones_pc (
    id_construccion UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    nombre VARCHAR(255) NOT NULL,
    descripcion TEXT,
    tipo_construccion VARCHAR(50) NOT NULL CHECK (tipo_construccion IN ('gaming', 'estacion_trabajo', 'oficina', 'servidor', 'personalizado')),
    rango_precio_objetivo VARCHAR(50), -- ej., '1000000-2000000' COP
    nivel_rendimiento VARCHAR(50) CHECK (nivel_rendimiento IN ('basico', 'medio', 'alto', 'extremo')),
    es_plantilla BOOLEAN DEFAULT false, -- Construcciones plantilla vs construcciones personalizadas de usuario
    creado_por UUID REFERENCES usuarios(id_usuario),
    es_publico BOOLEAN DEFAULT false,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla componentes construcción PC: Componentes en cada construcción
CREATE TABLE componentes_construccion_pc (
    id_componente_construccion UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_construccion UUID NOT NULL REFERENCES construcciones_pc(id_construccion) ON DELETE CASCADE,
    id_producto UUID NOT NULL REFERENCES productos(id_producto),
    id_variante UUID REFERENCES variantes_producto(id_variante),
    tipo_componente VARCHAR(50) NOT NULL, -- CPU, GPU, RAM, etc.
    cantidad INTEGER NOT NULL DEFAULT 1 CHECK (cantidad > 0),
    es_requerido BOOLEAN DEFAULT true,
    notas_compatibilidad TEXT,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- TABLAS DE CONSULTORÍA Y SERVICIOS
-- =============================================================================

-- Tabla solicitudes de consultoría: Servicios de consultoría técnica
CREATE TABLE consultorias (
    id_consultoria UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario),
    tipo_consultoria VARCHAR(50) NOT NULL 
        CHECK (tipo_consultoria IN ('construccion_pc', 'configuracion_red', 'instalacion_software', 'solucion_problemas', 'personalizado')),
    titulo VARCHAR(255) NOT NULL,
    descripcion TEXT NOT NULL,
    prioridad VARCHAR(20) DEFAULT 'media' CHECK (prioridad IN ('baja', 'media', 'alta', 'urgente')),
    estado VARCHAR(50) DEFAULT 'solicitada' 
        CHECK (estado IN ('solicitada', 'asignada', 'en_progreso', 'completada', 'cancelada')),
    horas_estimadas DECIMAL(5,2),
    tarifa_por_hora DECIMAL(10,2),
    estimado_total DECIMAL(12,2),
    horas_reales DECIMAL(5,2),
    costo_final DECIMAL(12,2),
    tecnico_asignado UUID REFERENCES usuarios(id_usuario),
    fecha_programada TIMESTAMP WITH TIME ZONE,
    fecha_completada TIMESTAMP WITH TIME ZONE,
    notas_cliente TEXT,
    notas_tecnico TEXT,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla contratos SLA: Acuerdos de nivel de servicio para clientes B2B
CREATE TABLE contratos_sla (
    id_sla UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario),
    nombre_contrato VARCHAR(255) NOT NULL,
    nivel_servicio VARCHAR(50) NOT NULL CHECK (nivel_servicio IN ('basico', 'estandar', 'premium', 'empresarial')),
    tiempo_respuesta_horas INTEGER NOT NULL,
    tiempo_resolucion_horas INTEGER NOT NULL,
    horas_cobertura VARCHAR(50) DEFAULT '9x5', -- 9am-5pm, 5 días
    cuota_mensual DECIMAL(12,2) NOT NULL,
    fecha_inicio DATE NOT NULL,
    fecha_fin DATE NOT NULL,
    activo BOOLEAN DEFAULT true,
    renovacion_automatica BOOLEAN DEFAULT false,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla tickets de soporte: Sistema de soporte al cliente
CREATE TABLE tickets_soporte (
    id_ticket UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    numero_ticket VARCHAR(50) UNIQUE NOT NULL,
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario),
    tecnico_asignado UUID REFERENCES usuarios(id_usuario),
    id_sla UUID REFERENCES contratos_sla(id_sla),
    categoria VARCHAR(50) NOT NULL,
    prioridad VARCHAR(20) DEFAULT 'media' CHECK (prioridad IN ('baja', 'media', 'alta', 'critica')),
    estado VARCHAR(50) DEFAULT 'abierto' 
        CHECK (estado IN ('abierto', 'en_progreso', 'esperando_cliente', 'resuelto', 'cerrado')),
    asunto VARCHAR(255) NOT NULL,
    descripcion TEXT NOT NULL,
    resolucion TEXT,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_resolucion TIMESTAMP WITH TIME ZONE,
    fecha_cierre TIMESTAMP WITH TIME ZONE,
    
    -- Seguimiento SLA
    sla_vencimiento_respuesta TIMESTAMP WITH TIME ZONE,
    sla_vencimiento_resolucion TIMESTAMP WITH TIME ZONE,
    primera_respuesta_en TIMESTAMP WITH TIME ZONE
);

-- =============================================================================
-- TABLAS DE PAGOS Y ENVÍOS
-- =============================================================================

-- Tabla pagos: Seguimiento de pagos
CREATE TABLE pagos (
    id_pago UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_pedido UUID NOT NULL REFERENCES pedidos(id_pedido),
    metodo_pago VARCHAR(50) NOT NULL 
        CHECK (metodo_pago IN ('tarjeta_credito', 'tarjeta_debito', 'transferencia_bancaria', 'efectivo', 'financiacion')),
    estado_pago VARCHAR(50) DEFAULT 'pendiente' 
        CHECK (estado_pago IN ('pendiente', 'procesando', 'completado', 'fallido', 'reembolsado', 'cancelado')),
    monto DECIMAL(12,2) NOT NULL CHECK (monto > 0),
    moneda VARCHAR(3) DEFAULT 'COP',
    id_transaccion VARCHAR(255), -- ID externo del procesador de pagos
    pasarela_pago VARCHAR(50),
    respuesta_pasarela JSONB,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_procesamiento TIMESTAMP WITH TIME ZONE,
    fecha_fallo TIMESTAMP WITH TIME ZONE,
    razon_fallo TEXT
);

-- Tabla envíos: Seguimiento de envío y entrega
CREATE TABLE envios (
    id_envio UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_pedido UUID NOT NULL REFERENCES pedidos(id_pedido),
    id_bodega UUID NOT NULL REFERENCES bodegas(id_bodega),
    transportadora VARCHAR(100) NOT NULL,
    numero_guia VARCHAR(255),
    metodo_envio VARCHAR(50) NOT NULL,
    fecha_estimada_entrega DATE,
    fecha_real_entrega TIMESTAMP WITH TIME ZONE,
    costo_envio DECIMAL(10,2) NOT NULL DEFAULT 0,
    peso_kg DECIMAL(8,3),
    dimensiones JSONB,
    estado VARCHAR(50) DEFAULT 'preparando' 
        CHECK (estado IN ('preparando', 'enviado', 'en_transito', 'en_reparto', 'entregado', 'fallido', 'devuelto')),
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tabla devoluciones: Devoluciones de productos y reembolsos
CREATE TABLE devoluciones (
    id_devolucion UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_pedido UUID NOT NULL REFERENCES pedidos(id_pedido),
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario),
    razon_devolucion VARCHAR(50) NOT NULL,
    estado_devolucion VARCHAR(50) DEFAULT 'solicitada' 
        CHECK (estado_devolucion IN ('solicitada', 'aprobada', 'rechazada', 'recibida', 'procesada', 'reembolsada')),
    elementos JSONB NOT NULL, -- Array de elementos devueltos con cantidades
    monto_reembolso DECIMAL(12,2),
    tarifa_restock DECIMAL(12,2) DEFAULT 0,
    costo_envio_devolucion DECIMAL(12,2) DEFAULT 0,
    notas_cliente TEXT,
    notas_admin TEXT,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_actualizacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_procesamiento TIMESTAMP WITH TIME ZONE
);

-- =============================================================================
-- TABLAS DEL SISTEMA DE RECOMENDACIONES
-- =============================================================================

-- Tabla recomendaciones de productos: Recomendaciones calculadas por lotes
CREATE TABLE recomendaciones_producto (
    id_recomendacion UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_usuario UUID NOT NULL REFERENCES usuarios(id_usuario),
    id_producto UUID NOT NULL REFERENCES productos(id_producto),
    tipo_recomendacion VARCHAR(50) NOT NULL 
        CHECK (tipo_recomendacion IN ('colaborativo', 'basado_contenido', 'tendencia', 'frecuentemente_comprado')),
    puntuacion DECIMAL(5,4) NOT NULL CHECK (puntuacion >= 0 AND puntuacion <= 1),
    razon TEXT,
    fecha_calculo TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    fecha_expiracion TIMESTAMP WITH TIME ZONE,
    
    UNIQUE(id_usuario, id_producto, tipo_recomendacion)
);

-- Tabla interacciones usuario: Datos de clickstream y comportamiento para recomendaciones
CREATE TABLE interacciones_usuario (
    id_interaccion UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    id_usuario UUID REFERENCES usuarios(id_usuario),
    id_sesion VARCHAR(255),
    tipo_interaccion VARCHAR(50) NOT NULL 
        CHECK (tipo_interaccion IN ('vista', 'click', 'agregar_carrito', 'quitar_carrito', 'compra', 'busqueda', 'resena')),
    id_producto UUID REFERENCES productos(id_producto),
    url_pagina VARCHAR(500),
    consulta_busqueda VARCHAR(255),
    tipo_dispositivo VARCHAR(50),
    agente_usuario TEXT,
    direccion_ip INET,
    metadatos JSONB,
    fecha_creacion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (fecha_creacion);

-- Crear particiones para interacciones de usuario (particiones semanales para alto volumen)
CREATE TABLE interacciones_usuario_2025_s37 PARTITION OF interacciones_usuario
    FOR VALUES FROM ('2025-09-08') TO ('2025-09-15');
CREATE TABLE interacciones_usuario_2025_s38 PARTITION OF interacciones_usuario
    FOR VALUES FROM ('2025-09-15') TO ('2025-09-22');
CREATE TABLE interacciones_usuario_2025_s39 PARTITION OF interacciones_usuario
    FOR VALUES FROM ('2025-09-22') TO ('2025-09-29');
CREATE TABLE interacciones_usuario_2025_s40 PARTITION OF interacciones_usuario
    FOR VALUES FROM ('2025-09-29') TO ('2025-10-06');


-- =============================================================================
-- ÍNDICES PARA OPTIMIZACIÓN DE RENDIMIENTO
-- =============================================================================

-- Índices tabla usuarios
CREATE INDEX idx_usuarios_correo ON usuarios(correo);
CREATE INDEX idx_usuarios_tipo_activo ON usuarios(tipo_usuario, activo);
CREATE INDEX idx_usuarios_fecha_creacion ON usuarios USING BRIN(fecha_creacion);

-- Índices tabla direcciones
CREATE INDEX idx_direcciones_id_usuario ON direcciones(id_usuario);
CREATE INDEX idx_direcciones_usuario_tipo ON direcciones(id_usuario, tipo_direccion);

-- Índices tabla categorías
CREATE INDEX idx_categorias_padre ON categorias(id_categoria_padre);
CREATE INDEX idx_categorias_slug ON categorias(slug);
CREATE INDEX idx_categorias_activa ON categorias(activa);

-- Índices tabla productos
CREATE INDEX idx_productos_sku ON productos(sku);
CREATE INDEX idx_productos_categoria ON productos(id_categoria);
CREATE INDEX idx_productos_proveedor ON productos(id_proveedor);
CREATE INDEX idx_productos_activo ON productos(activo);
CREATE INDEX idx_productos_precio ON productos(precio_base);
CREATE INDEX idx_productos_busqueda ON productos USING GIN(vector_busqueda);
CREATE INDEX idx_productos_especificaciones ON productos USING GIN(especificaciones);
CREATE INDEX idx_productos_fecha_creacion ON productos USING BRIN(fecha_creacion);

-- Índices tabla variantes de productos
CREATE INDEX idx_variantes_producto ON variantes_producto(id_producto);
CREATE INDEX idx_variantes_sku ON variantes_producto(sku);
CREATE INDEX idx_variantes_atributos ON variantes_producto USING GIN(atributos);

-- Índices tabla inventario
CREATE INDEX idx_inventario_producto_bodega ON inventario(id_producto, id_bodega);
CREATE INDEX idx_inventario_bodega ON inventario(id_bodega);
CREATE INDEX idx_inventario_stock_bajo ON inventario(id_bodega, cantidad_disponible) 
    WHERE cantidad_disponible <= punto_reorden;

-- Índices movimientos de inventario (en tabla particionada)
CREATE INDEX idx_movimientos_inventario_inventario ON movimientos_inventario(id_inventario, fecha_creacion);
CREATE INDEX idx_movimientos_inventario_referencia ON movimientos_inventario(id_referencia, tipo_referencia);
CREATE INDEX idx_movimientos_inventario_tipo_fecha ON movimientos_inventario(tipo_movimiento, fecha_creacion);

-- Índices tabla pedidos (aplicados a cada partición)
CREATE INDEX idx_pedidos_usuario ON pedidos(id_usuario, fecha_creacion);
CREATE INDEX idx_pedidos_estado ON pedidos(estado_pedido, fecha_creacion);
CREATE INDEX idx_pedidos_numero ON pedidos(numero_pedido);
CREATE INDEX idx_pedidos_tipo ON pedidos(tipo_pedido, fecha_creacion);

-- Índices elementos de pedido
CREATE INDEX idx_elementos_pedido_pedido ON elementos_pedido(id_pedido);
CREATE INDEX idx_elementos_pedido_producto ON elementos_pedido(id_producto);

-- Índices construcciones PC
CREATE INDEX idx_construcciones_pc_tipo ON construcciones_pc(tipo_construccion, es_publico);
CREATE INDEX idx_construcciones_pc_creador ON construcciones_pc(creado_por);
CREATE INDEX idx_componentes_construccion_pc_construccion ON componentes_construccion_pc(id_construccion);
CREATE INDEX idx_componentes_construccion_pc_producto ON componentes_construccion_pc(id_producto);

-- Índices consultorias
CREATE INDEX idx_consultorias_usuario ON consultorias(id_usuario);
CREATE INDEX idx_consultorias_tecnico ON consultorias(tecnico_asignado);
CREATE INDEX idx_consultorias_estado_tipo ON consultorias(estado, tipo_consultoria);
CREATE INDEX idx_consultorias_programada ON consultorias(fecha_programada) WHERE fecha_programada IS NOT NULL;

-- Índices tickets de soporte
CREATE INDEX idx_tickets_usuario ON tickets_soporte(id_usuario);
CREATE INDEX idx_tickets_tecnico ON tickets_soporte(tecnico_asignado);
CREATE INDEX idx_tickets_estado_prioridad ON tickets_soporte(estado, prioridad);
CREATE INDEX idx_tickets_sla_vencimiento ON tickets_soporte(sla_vencimiento_resolucion) WHERE sla_vencimiento_resolucion IS NOT NULL;
CREATE INDEX idx_tickets_numero ON tickets_soporte(numero_ticket);

-- Índices pagos
CREATE INDEX idx_pagos_pedido ON pagos(id_pedido);
CREATE INDEX idx_pagos_estado ON pagos(estado_pago, fecha_creacion);
CREATE INDEX idx_pagos_transaccion ON pagos(id_transaccion) WHERE id_transaccion IS NOT NULL;

-- Índices envíos
CREATE INDEX idx_envios_pedido ON envios(id_pedido);
CREATE INDEX idx_envios_guia ON envios(numero_guia) WHERE numero_guia IS NOT NULL;
CREATE INDEX idx_envios_estado ON envios(estado, fecha_creacion);

-- Índices recomendaciones
CREATE INDEX idx_recomendaciones_usuario_tipo ON recomendaciones_producto(id_usuario, tipo_recomendacion);
CREATE INDEX idx_recomendaciones_producto ON recomendaciones_producto(id_producto);
CREATE INDEX idx_recomendaciones_puntuacion ON recomendaciones_producto(id_usuario, puntuacion DESC);
CREATE INDEX idx_recomendaciones_expiracion ON recomendaciones_producto(fecha_expiracion) WHERE fecha_expiracion IS NOT NULL;

-- Índices interacciones usuario (en tabla particionada)
CREATE INDEX idx_interacciones_usuario_tiempo ON interacciones_usuario(id_usuario, fecha_creacion);
CREATE INDEX idx_interacciones_producto ON interacciones_usuario(id_producto, tipo_interaccion);
CREATE INDEX idx_interacciones_sesion ON interacciones_usuario(id_sesion, fecha_creacion);

-- =============================================================================
-- TRIGGERS Y FUNCIONES
-- =============================================================================

-- Función para actualizar timestamp fecha_actualizacion
CREATE OR REPLACE FUNCTION actualizar_fecha_actualizacion()
RETURNS TRIGGER AS $$
BEGIN
    NEW.fecha_actualizacion = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Aplicar triggers fecha_actualizacion a tablas relevantes
CREATE TRIGGER actualizar_usuarios_fecha_actualizacion BEFORE UPDATE ON usuarios
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_direcciones_fecha_actualizacion BEFORE UPDATE ON direcciones
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_categorias_fecha_actualizacion BEFORE UPDATE ON categorias
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_proveedores_fecha_actualizacion BEFORE UPDATE ON proveedores
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_productos_fecha_actualizacion BEFORE UPDATE ON productos
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_variantes_producto_fecha_actualizacion BEFORE UPDATE ON variantes_producto
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_bodegas_fecha_actualizacion BEFORE UPDATE ON bodegas
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_inventario_fecha_actualizacion BEFORE UPDATE ON inventario
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_pedidos_fecha_actualizacion BEFORE UPDATE ON pedidos
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_construcciones_pc_fecha_actualizacion BEFORE UPDATE ON construcciones_pc
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_consultorias_fecha_actualizacion BEFORE UPDATE ON consultorias
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_contratos_sla_fecha_actualizacion BEFORE UPDATE ON contratos_sla
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_tickets_soporte_fecha_actualizacion BEFORE UPDATE ON tickets_soporte
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_envios_fecha_actualizacion BEFORE UPDATE ON envios
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

CREATE TRIGGER actualizar_devoluciones_fecha_actualizacion BEFORE UPDATE ON devoluciones
    FOR EACH ROW EXECUTE FUNCTION actualizar_fecha_actualizacion();

-- Función para crear automáticamente entradas de log de auditoría
CREATE OR REPLACE FUNCTION crear_log_auditoria()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        INSERT INTO log_auditoria (nombre_tabla, id_registro, operacion, valores_antiguos, cambiado_por, direccion_ip)
        VALUES (TG_TABLE_NAME, OLD.id_usuario, TG_OP, row_to_json(OLD), 
                current_setting('app.usuario_actual_id', true)::UUID, inet_client_addr());
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO log_auditoria (nombre_tabla, id_registro, operacion, valores_antiguos, valores_nuevos, cambiado_por, direccion_ip)
        VALUES (TG_TABLE_NAME, NEW.id_usuario, TG_OP, row_to_json(OLD), row_to_json(NEW), 
                current_setting('app.usuario_actual_id', true)::UUID, inet_client_addr());
        RETURN NEW;
    ELSIF TG_OP = 'INSERT' THEN
        INSERT INTO log_auditoria (nombre_tabla, id_registro, operacion, valores_nuevos, cambiado_por, direccion_ip)
        VALUES (TG_TABLE_NAME, NEW.id_usuario, TG_OP, row_to_json(NEW), 
                current_setting('app.usuario_actual_id', true)::UUID, inet_client_addr());
        RETURN NEW;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- =============================================================================
-- VISTAS PARA CONSULTAS COMUNES
-- =============================================================================

-- Vista de inventario de productos con niveles de stock en todas las bodegas
CREATE VIEW v_inventario_producto AS
SELECT 
    p.id_producto,
    p.sku,
    p.nombre,
    p.marca,
    c.nombre AS nombre_categoria,
    SUM(i.cantidad_disponible) AS total_disponible,
    SUM(i.cantidad_reservada) AS total_reservado,
    COUNT(DISTINCT b.id_bodega) AS cantidad_bodegas,
    MIN(CASE WHEN i.cantidad_disponible > 0 THEN b.nombre END) AS primera_bodega_disponible
FROM productos p
LEFT JOIN categorias c ON p.id_categoria = c.id_categoria
LEFT JOIN inventario i ON p.id_producto = i.id_producto
LEFT JOIN bodegas b ON i.id_bodega = b.id_bodega
WHERE p.activo = true
GROUP BY p.id_producto, p.sku, p.nombre, p.marca, c.nombre;

-- Vista resumen de pedidos con información de cliente y pago
CREATE VIEW v_resumen_pedido AS
SELECT 
    pd.id_pedido,
    pd.numero_pedido,
    pd.estado_pedido,
    pd.tipo_pedido,
    pd.monto_total,
    pd.fecha_creacion,
    u.primer_nombre || ' ' || u.apellidos AS nombre_cliente,
    u.correo AS correo_cliente,
    u.tipo_usuario,
    COUNT(ep.id_elemento_pedido) AS cantidad_elementos,
    pg.estado_pago,
    e.estado AS estado_envio
FROM pedidos pd
JOIN usuarios u ON pd.id_usuario = u.id_usuario
LEFT JOIN elementos_pedido ep ON pd.id_pedido = ep.id_pedido
LEFT JOIN pagos pg ON pd.id_pedido = pg.id_pedido
LEFT JOIN envios e ON pd.id_pedido = e.id_pedido
GROUP BY pd.id_pedido, pd.numero_pedido, pd.estado_pedido, pd.tipo_pedido, pd.monto_total, 
         pd.fecha_creacion, u.primer_nombre, u.apellidos, u.correo, u.tipo_usuario, pg.estado_pago, e.estado;

-- Vista seguimiento estado SLA de tickets
CREATE VIEW v_estado_sla_ticket AS
SELECT 
    t.id_ticket,
    t.numero_ticket,
    t.estado,
    t.prioridad,
    t.fecha_creacion,
    t.sla_vencimiento_respuesta,
    t.sla_vencimiento_resolucion,
    t.primera_respuesta_en,
    t.fecha_resolucion,
    CASE 
        WHEN t.primera_respuesta_en IS NULL AND t.sla_vencimiento_respuesta < CURRENT_TIMESTAMP THEN 'respuesta_vencida'
        WHEN t.fecha_resolucion IS NULL AND t.sla_vencimiento_resolucion < CURRENT_TIMESTAMP THEN 'resolucion_vencida'
        WHEN t.fecha_resolucion IS NOT NULL THEN 'resuelto'
        ELSE 'en_tiempo'
    END AS estado_sla,
    EXTRACT(epoch FROM (COALESCE(t.primera_respuesta_en, CURRENT_TIMESTAMP) - t.fecha_creacion))/3600 AS tiempo_respuesta_horas,
    EXTRACT(epoch FROM (COALESCE(t.fecha_resolucion, CURRENT_TIMESTAMP) - t.fecha_creacion))/3600 AS tiempo_resolucion_horas
FROM tickets_soporte t
LEFT JOIN contratos_sla s ON t.id_sla = s.id_sla;

-- =============================================================================
-- NOTAS DE OPTIMIZACIÓN DE RENDIMIENTO
-- =============================================================================

/*
ESTRATEGIA DE PARTICIONADO:
1. Pedidos: Particiones mensuales basadas en fecha_creacion (alto volumen)
2. Interacciones usuario: Particiones semanales (muy alto volumen de datos de clickstream)
3. Movimientos inventario: Particiones trimestrales (volumen moderado)
4. Log auditoría: Particiones trimestrales (volumen moderado)
5. Eventos sistema: Particiones diarias (muy alto volumen de logs)

ESTRATEGIA DE INDEXACIÓN:
1. Índices B-tree para búsquedas exactas y consultas de rango
2. Índices GIN para columnas JSONB y búsqueda de texto completo
3. Índices BRIN para datos de series temporales (columnas fecha_creacion)
4. Índices parciales para consultas filtradas (ej., solo registros activos)
5. Índices compuestos para patrones de consulta comunes

OPTIMIZACIÓN DE CONSULTAS:
1. Usar agrupamiento de conexiones (PgBouncer)
2. Réplicas de lectura para análisis y reportes
3. Vistas materializadas para agregaciones complejas
4. Caché de resultados de consulta (Redis)
5. Uso apropiado de EXPLAIN ANALYZE para ajuste de consultas

CONSIDERACIONES DE ESCALABILIDAD:
1. Particionado horizontal (sharding) por id_usuario o región geográfica
2. Réplicas de lectura en diferentes regiones
3. Hot-standby para alta disponibilidad
4. VACUUM y ANALYZE regulares para mantenimiento
5. Monitorear log de consultas lentas y pg_stat_statements
*/

-- Otorgar permisos (ejemplo para rol de aplicación)
-- CREATE ROLE app_tecno_ecommerce WITH LOGIN PASSWORD 'tu_contrasena_segura';
-- GRANT CONNECT ON DATABASE tecno_ecommerce TO app_tecno_ecommerce;
-- GRANT USAGE ON SCHEMA public TO app_tecno_ecommerce;
-- GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_tecno_ecommerce;
-- GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_tecno_ecommerce;