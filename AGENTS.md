<!-- BEGIN:reparto-app-design-rules -->
# Reglas Obligatorias de Diseño e Interfaz (REPARTO-App)

## 1. Prohibición Absoluta de Tonos Azules o Azules Obscuros
- **Cero tonos azules en toda la aplicación**: No debe existir ningún tono azul, azul obscuro, celeste, cian, índigo, azul marino, violeta-azul ni grises azulados (`slate`) en fondos, tarjetas, botones, bordes, sombras, textos, íconos, badges o marcadores de mapa.
- **Colores prohibidos**: Queda estrictamente prohibido usar `Colors.blue*`, `Colors.indigo*`, `Colors.cyan*`, `Colors.lightBlue*`, o hexadecimales con sesgo azul/slate como `#0F172A`, `#1E293B`, `#111827`, `#334155`, `#374151`, `#475569`, `#4B5563`, `#64748B`, `#6B7280`, `#94A3B8`, `#9CA3AF`, `#CBD5E1`, `#E2E8F0`, `#E5E7EB`, `#F1F5F9`, `#F3F4F6`, `#F8FAFC`, `#090B10`, `#0D1220`, `#11131A`, `#1A1C26`, `#0A0D14`, `#38BDF8`, `#6366F1`, `#06B6D4`, `#3B82F6`, `#0284C7`, `#1A73E8`, `#4C1D95`, `#E8F0FE`, `#E0F2FE`, `#F5F3FF`.
- **Paleta oficial permitida**:
  - **Marca principal**: Naranja-Rojo `#F7340C` (`RepartoColors.primaryOrange` / `primaryRed`), hover `#E12600`, gradiente `#FF542E`.
  - **Negros y grises neutros puros** (R = G = B, sin tinte azul): `#000000`, `#0A0A0A`, `#111111`, `#141414`, `#171717`, `#1F1F1F`, `#262626`, `#404040`, `#525252`, `#737373`, `#A3A3A3`, `#D4D4D4`, `#E5E5E5`, `#F5F5F5`, `#FAFAFA`, `#FFFFFF`.
  - **Aura cálido oscuro**: `#270B03`, `#3D1204`, `#571B06`.
  - **Estados semánticos sin azul**: Esmeralda `#10B981` (entregado / activo / destino), Ámbar `#F59E0B` (pendiente / sucursal), Naranja `#FB923C` (preparando), Naranja-Rojo `#F7340C` (en ruta / acción principal), Carbón neutro `#262626` (listo), Rojo `#DC2626` (cancelado / peligro).

## 2. Estética Obligatoria de Íconos (Sin Relleno + Círculo `AuraIconCircle`)
- **Todos los íconos deben ser sin relleno (`outlined`)**:
  - Usar siempre la variante de contorno de Material (`Icons.*_outlined` o `Icons.*_outline`), o íconos de trazo puro cuando no exista sufijo `_outlined` (como `Icons.add`, `Icons.remove`, `Icons.close`, `Icons.check`, `Icons.chevron_right`, `Icons.refresh`, `Icons.logout`).
  - Queda prohibido usar íconos sólidos o con relleno (`*_rounded` rellenos o íconos base sólidos como `Icons.storefront_rounded`, `Icons.location_on_rounded`, `Icons.person_rounded`, `Icons.check_circle_rounded`, `Icons.star_rounded`, `Icons.phone_rounded`).
- **Contenedor circular obligatorio (`AuraIconCircle`)**:
  - Los íconos de encabezados de sección, acciones de barra superior, tarjetas, modales, filas informativas, KPIs, estados vacíos y listados deben ir dentro de `AuraIconCircle` (`lib/core/widgets/reparto_card.dart`), manteniendo exactamente esta estética:
    - Círculo perfecto (`BoxShape.circle`).
    - Fondo con degradado diagonal translúcido desde `#F7340C` al 14–16% en la esquina superior izquierda hasta blanco `#FFFFFF` al 92% en la esquina inferior derecha.
    - Borde neutro sutil de `1 px` (`Colors.black.withValues(alpha: 0.08)`).
    - Sombra exterior suave (aplicada fuera de `ClipOval` para que no se recorte).
    - Ícono interior **sin relleno** (`*_outlined`) en color `#F7340C` (`RepartoColors.primaryOrange`) o el color de acento cálido/semántico correspondiente (sin azul).
    - Nunca usar círculos rellenos de naranja sólido con ícono blanco en lugar de esta estética.

## 3. Reglas de Botones Transparentes (Fondo solo en `Container`)
- **Los botones nunca deben tener fondo propio**: Todo botón (`ElevatedButton`, `OutlinedButton`, `TextButton`, `IconButton`) debe mantener `backgroundColor: Colors.transparent`, `shadowColor: Colors.transparent` y `surfaceTintColor: Colors.transparent` (y queda prohibido usar variantes rellenas como `IconButton.filled` o `IconButton.filledTonal`).
- **Fondo en el `Container` envolvente**: Si un botón requiere color de fondo, degradado, borde o sombra, ese estilo debe colocarse en el `Container` (`BoxDecoration`) que envuelve al botón, nunca en el botón en sí.

## 4. Reglas de Textos Visibles al Usuario
- **Cero términos técnicos visibles para el cliente**: Nunca mostrar al usuario final textos que mencionen tecnologías internas, proveedores o conceptos técnicos (`JSON`, `Supabase`, `Mapbox`, `API`, `Token`, `Endpoint`, `Schema`, etc.). Usar siempre lenguaje claro orientado al negocio y al usuario final.
<!-- END:reparto-app-design-rules -->
