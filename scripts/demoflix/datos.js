// Datos estáticos de ejemplo para DemoFlix (bar + peluquería).
// Las imágenes son de Unsplash; el script comprueba cada una antes de usarla.
const U = (id) => `https://images.unsplash.com/photo-${id}?w=600&h=600&fit=crop`;

const CATEGORIAS_TPV = ['Cafetería', 'Desayunos', 'Tapas', 'Raciones', 'Principales', 'Hamburguesas y pizzas', 'Postres', 'Bebidas', 'Vinos y cervezas', 'Cócteles'];

// [nombre, categoria, precio, destino, alergenos, descripcion, imagen(es) candidata(s)]
const CATALOGO = [
  ['Café solo', 'Cafetería', 1.3, 'barra', [], 'Espresso de tueste natural', ['1509042239860-f550ce710b93']],
  ['Café con leche', 'Cafetería', 1.6, 'barra', ['leche'], 'Con leche entera o vegetal', ['1461023058943-07fcbe16d735', '1509042239860-f550ce710b93']],
  ['Capuchino', 'Cafetería', 2.2, 'barra', ['leche'], 'Con espuma de leche y cacao', ['1572442388796-11668a67e53d', '1509042239860-f550ce710b93']],
  ['Té / Infusión', 'Cafetería', 1.5, 'barra', [], 'Té verde, rojo, manzanilla o poleo', ['1556679343-c7306c1976bc']],
  ['Tostada con tomate', 'Desayunos', 2.5, 'cocina', ['gluten'], 'Pan de pueblo, tomate rallado y AOVE', ['1586444248902-2f64eddc13df']],
  ['Tostada de aguacate', 'Desayunos', 4.5, 'cocina', ['gluten'], 'Aguacate, huevo poché y semillas', ['1541519227354-08fa5d50c44d', '1586444248902-2f64eddc13df']],
  ['Tortitas con sirope', 'Desayunos', 5.0, 'cocina', ['gluten', 'huevos', 'leche'], 'Tres tortitas con sirope de arce y frutos rojos', ['1567620905732-2d1ec7ab7445']],
  ['Zumo de naranja natural', 'Desayunos', 3.0, 'barra', [], 'Exprimido al momento', ['1621506289937-a8e4df240d0b']],
  ['Patatas bravas', 'Tapas', 4.5, 'cocina', ['huevos'], 'Con salsa brava casera y alioli', ['1573080496219-bb080dd4f877']],
  ['Tortilla española', 'Tapas', 3.5, 'cocina', ['huevos'], 'Pincho de tortilla jugosa, con o sin cebolla', ['1565958011703-44f9829ba187']],
  ['Aceitunas aliñadas', 'Tapas', 2.5, 'barra', [], 'Aliño de la casa', ['1474979266404-7eaacbcd87c5']],
  ['Jamón ibérico', 'Raciones', 16.0, 'cocina', [], 'Ración de jamón ibérico de cebo cortado a cuchillo', ['1615361200141-f45040f367be']],
  ['Croquetas caseras', 'Raciones', 8.5, 'cocina', ['gluten', 'leche'], '8 croquetas de jamón y boletus', ['1599487488170-d11ec9c172f0', '1573080496219-bb080dd4f877']],
  ['Alitas de pollo', 'Raciones', 9.0, 'cocina', [], 'Alitas crujientes con salsa barbacoa', ['1608039755401-742074f0548d', '1527477396000-e27163b481c2']],
  ['Ensalada César', 'Principales', 10.5, 'cocina', ['gluten', 'huevos', 'leche', 'pescado'], 'Lechuga romana, pollo, parmesano y picatostes', ['1550304943-4f24f54ddde9', '1546069901-ba9599a7e63c']],
  ['Bowl de quinoa', 'Principales', 11.0, 'cocina', [], 'Quinoa, verduras asadas, garbanzos y hummus', ['1512621776951-a57141f2eefd']],
  ['Pasta carbonara', 'Principales', 11.5, 'cocina', ['gluten', 'huevos', 'leche'], 'Spaghetti, guanciale, yema y pecorino', ['1612874742237-6526221588e3', '1473093295043-cdd812d0e601']],
  ['Paella de marisco', 'Principales', 15.0, 'cocina', ['crustaceos', 'moluscos'], 'Por persona, mínimo dos', ['1534080564583-6be75777b70a', '1515443961218-a51367888e4b']],
  ['Entrecot a la brasa', 'Principales', 19.5, 'cocina', [], 'Con patatas y pimientos de Padrón', ['1600891964092-4316c288032e', '1504674900247-0877df9cc836']],
  ['Brochetas de pollo', 'Principales', 12.0, 'cocina', [], 'Con verduras a la parrilla', ['1555939594-58d7cb561ad1']],
  ['Hamburguesa clásica', 'Hamburguesas y pizzas', 12.5, 'cocina', ['gluten', 'leche'], 'Ternera 180 g, cheddar, bacon y patatas', ['1568901346375-23c9450c58cd']],
  ['Hamburguesa doble', 'Hamburguesas y pizzas', 14.5, 'cocina', ['gluten', 'leche'], 'Doble carne, doble queso, cebolla caramelizada', ['1551782450-a2132b4ba21d', '1568901346375-23c9450c58cd']],
  ['Pizza margarita', 'Hamburguesas y pizzas', 10.0, 'cocina', ['gluten', 'leche'], 'Tomate, mozzarella fior di latte y albahaca', ['1565299624946-b28f40a0ae38']],
  ['Pizza pepperoni', 'Hamburguesas y pizzas', 11.5, 'cocina', ['gluten', 'leche'], 'Con pepperoni picante', ['1628840042765-356cda07504e', '1513104890138-7c749659a591']],
  ['Tarta de queso', 'Postres', 5.5, 'cocina', ['leche', 'huevos', 'gluten'], 'Cremosa, al estilo La Viña', ['1578985545062-69928b1d9587']],
  ['Coulant de chocolate', 'Postres', 6.0, 'cocina', ['gluten', 'huevos', 'leche'], 'Con helado de vainilla', ['1606313564200-e75d5e30476c', '1578985545062-69928b1d9587']],
  ['Helado artesano', 'Postres', 4.0, 'barra', ['leche'], 'Dos bolas a elegir', ['1497034825429-c343d7c6a68f', '1563805042-7684c019e1cb']],
  ['Coca-Cola', 'Bebidas', 2.5, 'barra', [], '33 cl', ['1622483767028-3f66f32aef97']],
  ['Agua mineral', 'Bebidas', 1.8, 'barra', [], '50 cl', ['1548839140-29a749e1cf4d']],
  ['Limonada casera', 'Bebidas', 3.0, 'barra', [], 'Con hierbabuena', ['1657355979428-8d1df38157a5']],
  ['Caña de cerveza', 'Vinos y cervezas', 2.2, 'barra', ['gluten'], 'Cerveza de barril', ['1608270586620-248524c67de9']],
  ['Copa de vino tinto', 'Vinos y cervezas', 3.5, 'barra', ['sulfitos'], 'Ribera del Duero crianza', ['1510812431401-41d2bd2722f3']],
  ['Copa de vino blanco', 'Vinos y cervezas', 3.5, 'barra', ['sulfitos'], 'Verdejo de Rueda', ['1560148218-1a83060f7b32']],
  ['Mojito', 'Cócteles', 8.0, 'barra', [], 'Ron blanco, lima, hierbabuena y soda', ['1551538827-9c037cb4f32a', '1514362545857-3bc16c4c7d1b']],
  ['Gin tonic', 'Cócteles', 9.0, 'barra', [], 'Ginebra premium con tónica y cítricos', ['1514362545857-3bc16c4c7d1b', '1544145945-f90425340c7e']],
].map(([nombre, categoria, precio, destino, alergenos, descripcion, fotos]) => ({
  nombre, categoria, precio, destino, alergenos, descripcion, fotos: fotos.map(U),
}));

// Servicios de peluquería: [nombre, categoria, precio, minutos, descripcion]
const SERVICIOS_PELU = [
  ['Corte de caballero', 'Corte', 14, 30, 'Corte a tijera o máquina con lavado'],
  ['Corte y peinado mujer', 'Corte', 24, 45, 'Lavado, corte y peinado'],
  ['Corte infantil', 'Corte', 10, 20, 'Hasta 12 años'],
  ['Arreglo de barba', 'Barbería', 9, 20, 'Perfilado con navaja y toalla caliente'],
  ['Corte + barba', 'Barbería', 20, 45, 'Combo completo'],
  ['Lavado y peinado', 'Peinado', 15, 30, 'Brushing o ondas'],
  ['Tinte raíz', 'Color', 32, 60, 'Tinte sin amoniaco'],
  ['Mechas balayage', 'Color', 75, 120, 'Incluye matiz y peinado'],
  ['Tratamiento de keratina', 'Tratamientos', 90, 120, 'Alisado y nutrición'],
  ['Hidratación capilar', 'Tratamientos', 22, 30, 'Mascarilla y masaje craneal'],
  ['Manicura semipermanente', 'Estética', 20, 45, 'Esmaltado de larga duración'],
  ['Diseño de cejas', 'Estética', 12, 20, 'Depilación con hilo y diseño'],
];

const NOMBRES = ['Lucía Martín', 'Pablo Ruiz', 'Sofía Gómez', 'Daniel Herrera', 'Marta Navarro', 'Alejandro Díaz', 'Paula Moreno',
  'Hugo Jiménez', 'Elena Romero', 'Mario Alonso', 'Carla Gutiérrez', 'Adrián Torres', 'Irene Vázquez', 'Sergio Ramos',
  'Noelia Castro', 'Rubén Ortega', 'Claudia Molina', 'Iván Delgado', 'Andrea Serrano', 'Raúl Blanco', 'Nerea Suárez',
  'Javier Prieto', 'Alba Medina', 'Óscar Cano', 'Laura Vidal'];

const EMPRESAS_CLIENTES = [
  { nombre: 'Eventos Alcarria S.L.', nif: 'B19456781', direccion: 'C/ Mayor 12', localidad: 'Guadalajara', cp: '19001' },
  { nombre: 'Gestoría Henares S.L.', nif: 'B19873452', direccion: 'Av. del Ejército 4', localidad: 'Guadalajara', cp: '19004' },
  { nombre: 'Club Deportivo Arriaca', nif: 'G19234567', direccion: 'C/ Cifuentes 30', localidad: 'Guadalajara', cp: '19003' },
  { nombre: 'Inmobiliaria Sigüenza S.L.', nif: 'B19654328', direccion: 'Plaza Mayor 2', localidad: 'Sigüenza', cp: '19250' },
  { nombre: 'Colegio San Ignacio', nif: 'R1900123J', direccion: 'C/ Toledo 18', localidad: 'Guadalajara', cp: '19002' },
];

const PROVEEDORES = [
  { id: 'makro', nombre: 'Makro Distribución Mayorista S.A.', nif: 'A28647451', email: 'clientes@makro.example.com', telefono: '949 210 100', categoria: 'materia_prima', direccion: 'Pol. Ind. El Henares', ciudad: 'Guadalajara' },
  { id: 'cerveza', nombre: 'Distribuciones Cerveceras Henares S.L.', nif: 'B19111222', email: 'pedidos@cerveceras.example.com', telefono: '949 223 344', categoria: 'bebidas', direccion: 'C/ Francisco Medina 8', ciudad: 'Guadalajara' },
  { id: 'cafe', nombre: 'Cafés Alcarria Tostadores S.L.', nif: 'B19333444', email: 'ventas@cafesalcarria.example.com', telefono: '949 255 600', categoria: 'materia_prima', direccion: 'C/ Ingeniero Mariño 40', ciudad: 'Guadalajara' },
  { id: 'fruta', nombre: 'Frutas y Verduras El Huerto C.B.', nif: 'E19555666', email: 'elhuerto@example.com', telefono: '666 120 340', categoria: 'materia_prima', direccion: 'Mercado de Abastos, puesto 14', ciudad: 'Guadalajara' },
  { id: 'luz', nombre: 'Eléctrica del Centro S.A.', nif: 'A19777888', email: 'facturas@electricacentro.example.com', telefono: '900 100 200', categoria: 'suministros', direccion: 'Av. de Castilla 1', ciudad: 'Guadalajara' },
  { id: 'local', nombre: 'Inmuebles Plaza Mayor S.L.', nif: 'B19999000', email: 'administracion@inmueblesplaza.example.com', telefono: '949 200 300', categoria: 'alquiler', direccion: 'Plaza Mayor 5', ciudad: 'Guadalajara' },
  { id: 'cosmetica', nombre: 'Cosmética Profesional Iberia S.L.', nif: 'B28123987', email: 'pedidos@cosmeticaiberia.example.com', telefono: '910 555 777', categoria: 'materia_prima', direccion: 'C/ Alcalá 200', ciudad: 'Madrid' },
];

const EMPLEADOS_NUEVOS = [
  { id: 'dv_emp_carmen', nombre: 'Carmen Ortiz Lara', puesto: 'Camarera / Estilista', turno: 'manana', pin: '2468', color_index: 2 },
  { id: 'dv_emp_javier', nombre: 'Javier Molina Ruiz', puesto: 'Cocinero / Barbero', turno: 'tarde', pin: '1357', color_index: 3 },
];

const TURNOS = {
  manana: { hora_entrada: '08:00', hora_salida: '16:00', entrada: [8, 0], salida: [16, 0], pausa: [11, 0, 20] },
  tarde: { hora_entrada: '15:00', hora_salida: '23:00', entrada: [15, 0], salida: [23, 0], pausa: [19, 0, 30] },
  partido: { hora_entrada: '10:00', hora_salida: '20:00', entrada: [10, 0], salida: [20, 0], pausa: [14, 0, 60] },
};

module.exports = { CATEGORIAS_TPV, CATALOGO, SERVICIOS_PELU, NOMBRES, EMPRESAS_CLIENTES, PROVEEDORES, EMPLEADOS_NUEVOS, TURNOS };
