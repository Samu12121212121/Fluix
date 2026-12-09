import 'articulo_campana.dart';

// Semana 1 del calendario de blog: del 9 al 12 de diciembre de 2026.
// Cifras de normativa revisadas el 9/12/2026; confirmar en BOE/AEAT antes de
// cada publicación. Los ejemplos con números son ilustrativos y lo dicen.

final List<ArticuloCampana> articulosSemana1 = [
  ArticuloCampana(
    numero: 1, anio: 2026, mes: 12, dia: 9, hora: 9,
    titulo: 'VeriFactu se aplaza a octubre de 2028: qué cambia y qué no',
    slug: 'verifactu-se-aplaza-octubre-2028',
    resumen: 'El BOE del 25 de noviembre retrasa VeriFactu al 6 de octubre de 2028 para todos. Te contamos qué cambia, qué no y qué te conviene hacer ya.',
    keywords: ['verifactu', 'verifactu 2028', 'aplazamiento verifactu', 'real decreto-ley 43/2026'],
    etiquetas: ['Normativa', 'VeriFactu'],
    imagen: '1554224155-6726b3ff858f',
    html: r'''<p><strong>VeriFactu ya no es obligatorio en 2027.</strong> El Real Decreto-ley 43/2026, publicado en el BOE el 25 de noviembre de 2026, retrasa la obligación hasta el <strong>6 de octubre de 2028</strong>, tanto para sociedades como para autónomos.</p>
<h2>Qué es VeriFactu, en dos líneas</h2>
<p>Es el reglamento que obliga a que los programas de facturación y los TPV generen facturas que no se puedan cambiar sin dejar rastro. Cada factura lleva una huella encadenada con la anterior y un código QR que el cliente puede leer para comprobarla en Hacienda.</p>
<h2>Las fechas, antes y ahora</h2>
<ul>
<li><strong>Antes</strong> (Real Decreto-ley 15/2025): sociedades el 1 de enero de 2027; autónomos y resto el 1 de julio de 2027.</li>
<li><strong>Ahora</strong> (Real Decreto-ley 43/2026): el 6 de octubre de 2028, el mismo día en que termina el plazo de la factura electrónica entre empresas para pymes y autónomos.</li>
</ul>
<p>Hacienda lo había anunciado en octubre, pero hasta que no salió en el BOE las fechas de 2027 seguían vigentes. Ahora ya es norma. Como todo real decreto-ley, el Congreso tiene que convalidarlo en los 30 días siguientes a su publicación; si no lo hiciera, volverían las fechas anteriores. Te lo contaremos aquí.</p>
<h2>Qué no cambia</h2>
<ul>
<li><strong>Las reglas son las mismas.</strong> Solo se mueve la fecha: huella, QR, registro de cada factura y de cada anulación.</li>
<li><strong>Los fabricantes de programas</strong> tenían que tener sus productos adaptados antes. Si tu programa ya cumple, puedes usarlo desde hoy de forma voluntaria.</li>
<li><strong>La obligación de facturar bien</strong> sigue igual: numeración correlativa, datos completos y conservar las facturas.</li>
</ul>
<h2>Qué te conviene hacer ahora</h2>
<p>Dos años parecen mucho, pero el año 2027 ya enseñó que los cambios de última hora se pagan con colas, prisas y técnicos sin hueco. Tres pasos sencillos:</p>
<ol>
<li><strong>Pregunta a tu proveedor</strong> si tu TPV o tu programa de facturas ya cumple VeriFactu, y pídelo por escrito.</li>
<li><strong>Si tienes que cambiar de programa, hazlo en un mes tranquilo</strong>, no en septiembre de 2028. Enero y febrero suelen ser buenos meses para hostelería y comercio.</li>
<li><strong>Junta el cambio con la factura electrónica.</strong> Si vendes a otras empresas, en octubre de 2028 también tendrás que enviarles factura electrónica. Mejor un solo cambio que dos.</li>
</ol>
'''
        + cierreFluix(
          'El TPV y la facturación de Fluix ya generan cada factura con huella encadenada, código QR y envío a la Agencia Tributaria. Lo usas hoy igual que lo usarás en 2028: no tendrás que cambiar nada cuando llegue la fecha.',
          '/unete-guadalajara#reserva',
          'Prueba Fluix 10 días sin compromiso',
        )
        + '<p><small>Fuente: Real Decreto-ley 43/2026, BOE del 25 de noviembre de 2026. Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 2, anio: 2026, mes: 12, dia: 9, hora: 16, minuto: 30,
    titulo: '¿Cuánto pagas al año en apps sin darte cuenta?',
    slug: 'cuanto-pagas-en-apps-al-ano',
    resumen: 'TPV, reservas, facturas, fichaje, web… Cada app cobra poco al mes, pero juntas suman mucho al año. Haz la cuenta con tus números en diez minutos.',
    keywords: ['coste apps negocio', 'cuánto cuesta un tpv', 'software para negocios precio', 'ahorrar en suscripciones'],
    etiquetas: ['Dinero y gestión'],
    imagen: '1460925895917-afdab827c52f',
    html: r'''<p><strong>Casi ningún negocio sabe cuánto paga al año en programas y apps.</strong> Cada una cobra «solo» 20, 30 o 50 € al mes, pero se pagan con tarjetas distintas, en fechas distintas, y nunca se suman. Te proponemos hacer la cuenta hoy, con tus extractos delante.</p>
<h2>Paso 1: haz la lista</h2>
<p>Abre el extracto del banco de los últimos tres meses y apunta todo lo que se repite cada mes. En un bar, una peluquería o una tienda suele aparecer esto:</p>
<ul>
<li><strong>TPV o programa de caja</strong>, a veces con un cargo aparte por cada terminal.</li>
<li><strong>App de reservas o de citas</strong>, con cuota y, en algunas, comisión por cada cliente nuevo.</li>
<li><strong>Programa de facturas</strong> o la parte de la gestoría que cobra por meterlas.</li>
<li><strong>Control horario</strong> para el registro de jornada.</li>
<li><strong>Nóminas</strong>, si las hace la gestoría, normalmente por trabajador y mes.</li>
<li><strong>Web, dominio y correo</strong>, que a menudo se pagan una vez al año y se olvidan.</li>
<li><strong>Tarjeta de fidelización</strong>, carta digital, encuestas…</li>
</ul>
<h2>Paso 2: pásalo a año</h2>
<p>Multiplica cada cuota mensual por 12 y suma las anuales. Añade las comisiones: si una plataforma te cobra por cliente nuevo, mira cuántos te llegaron el último mes y multiplica.</p>
<h2>Un ejemplo para orientarte</h2>
<p>Estas cifras son <strong>de ejemplo</strong>, no de ningún proveedor concreto: un bar con cuatro personas en plantilla que paga 45 € al mes de TPV, 35 € de reservas, 20 € de facturas, 25 € de control horario y 40 € de web. Son 165 € al mes, <strong>1.980 € al año</strong>, sin contar nóminas ni comisiones. Muchos dueños, al hacer esta cuenta, dicen la misma frase: «pensaba que eran cuatro duros».</p>
<h2>Paso 3: cuenta también el tiempo</h2>
<p>El dinero es solo una parte. Cuando cada cosa está en una app distinta, los datos se apuntan dos veces: la reserva en una, el cobro en otra, la factura en otra. Pregúntate cuánto tiempo pierdes a la semana pasando datos de un sitio a otro o buscando dónde está cada cosa. Una hora a la semana son más de 50 horas al año.</p>
<h2>Qué hacer con el resultado</h2>
<ul>
<li><strong>Cancela lo que no usas.</strong> Siempre aparece alguna suscripción olvidada.</li>
<li><strong>Junta lo que se solapa.</strong> Si dos apps hacen lo mismo a medias, quédate con una.</li>
<li><strong>Revisa las permanencias</strong> antes de cambiar: mira la fecha de renovación y avisa con tiempo.</li>
</ul>
<p>Ojo: no a todo el mundo le sale más barato juntarlo todo. Lo que sí notan todos es el orden de tenerlo en un solo sitio.</p>
'''
        + cierreFluix(
          'Fluix junta en una sola app el TPV, las reservas, las facturas, el fichaje, las nóminas y tu web. Mete tus cifras en nuestra calculadora y verás en un minuto si te sale a cuenta.',
          '/unete-guadalajara#ahorro',
          'Abrir la calculadora de ahorro',
        ),
  ),

  ArticuloCampana(
    numero: 3, anio: 2026, mes: 12, dia: 9, hora: 22,
    titulo: 'Menú de Navidad: cómo ponerle precio sin perder dinero',
    slug: 'precio-menu-navidad-escandallo',
    resumen: 'El precio de un menú de Navidad no se copia del de al lado: se calcula. Escandallo paso a paso, con merma, bebida y personal, y el margen que conviene buscar.',
    keywords: ['precio menú navidad', 'escandallo', 'cómo calcular precio menú', 'food cost'],
    etiquetas: ['Hostelería', 'Sectores'],
    imagen: '1414235077428-338989a2e8c0',
    html: r'''<p><strong>Un menú de Navidad bien vendido puede ser tu mejor mes del año, y uno mal calculado, una ruina con el comedor lleno.</strong> La clave es saber cuánto te cuesta de verdad cada cubierto antes de poner el precio. A eso se le llama escandallo.</p>
<h2>1. El coste de cada plato</h2>
<p>Para cada plato, apunta cada ingrediente con la cantidad que lleva <strong>una ración</strong> y su precio de compra. Usa los precios de diciembre, no los de octubre: el marisco, el cordero y algunas verduras suben estas semanas.</p>
<h2>2. La merma</h2>
<p>Lo que compras no es lo que sirves. Un pescado entero pierde cabeza, espinas y piel; una pieza de carne pierde grasa y peso al asarse. Pesa antes y después y calcula el coste por kilo <strong>limpio</strong>. Si un rodaballo te cuesta 18 €/kg y aprovechas el 45 %, el kilo útil te sale a 40 €.</p>
<h2>3. Lo que no se ve</h2>
<ul>
<li><strong>Pan, aperitivo, turrones y café</strong>: suman más de lo que parece.</li>
<li><strong>Bebida incluida</strong>: decide cuánto vino por persona (media botella es lo habitual) y pon un límite claro en la carta.</li>
<li><strong>Personal extra</strong>: los refuerzos de esas noches cuentan en el coste del menú.</li>
</ul>
<h2>4. Un ejemplo con números</h2>
<p>Cifras <strong>de ejemplo</strong> para un menú por persona: entrantes 6,50 €, principal 9,00 €, postre y dulces 2,20 €, pan y café 1,10 €, bebida 4,20 €. Total de producto: 23 €.</p>
<p>Si quieres que el producto sea en torno al 30 % del precio sin IVA, el menú tendría que salir por unos 77 € sin IVA, unos <strong>85 € con el 10 % de IVA</strong>. Si con eso te quedas por encima de lo que paga tu clientela, no bajes el precio: cambia el plato más caro.</p>
<h2>5. Cómo protegerte de los imprevistos</h2>
<ul>
<li><strong>Pide señal</strong> en los grupos y deja por escrito hasta cuándo se puede cambiar el número de comensales.</li>
<li><strong>Cierra el número de cubiertos</strong> 48 horas antes para no comprar de más.</li>
<li><strong>Ofrece suplementos</strong> (marisco, vino mejor, copa) en vez de subir el precio base.</li>
</ul>
<h2>6. Después de las fiestas</h2>
<p>Apunta cuántos menús vendiste, qué sobró y qué plato pidió más gente. Es la mejor información para el año que viene.</p>
'''
        + cierreFluix(
          'Con Fluix publicas tu menú de Navidad en la web desde el móvil, con precio, alérgenos y reserva directa. Si cambias un plato, la web se actualiza al momento.',
          '/tu-web-carta',
          'Ver cómo queda una carta en la web',
        ),
  ),

  ArticuloCampana(
    numero: 4, anio: 2026, mes: 12, dia: 10, hora: 9,
    titulo: 'Factura electrónica entre empresas: fechas de 2027 y 2028',
    slug: 'factura-electronica-b2b-fechas',
    resumen: 'Si vendes a otras empresas o autónomos, tendrás que enviarles factura electrónica. Quién empieza en 2027, quién en 2028 y en qué se diferencia de VeriFactu.',
    keywords: ['factura electrónica obligatoria', 'factura electrónica b2b', 'ley crea y crece factura', 'orden HAC/1028/2026'],
    etiquetas: ['Normativa', 'Facturación'],
    imagen: '1554224155-6726b3ff858f',
    html: r'''<p><strong>La factura electrónica entre empresas ya tiene calendario.</strong> Según la Orden HAC/1028/2026, que desarrolla el Real Decreto 238/2026, quien facturó más de 8 millones de euros en 2026 empieza el <strong>6 de octubre de 2027</strong>, y el resto de empresas y autónomos el <strong>6 de octubre de 2028</strong>.</p>
<h2>A quién afecta</h2>
<p>A las facturas que emites <strong>a otras empresas y autónomos</strong>. Si tu negocio vende solo a particulares (un bar, una peluquería, una tienda de barrio), el ticket o la factura simplificada al cliente final no cambian por esta norma. Pero casi todos tenemos algún cliente empresa: la comida de empresa, el catering, el bono que paga una compañía…</p>
<h2>Qué significa «factura electrónica»</h2>
<p>Un PDF por correo <strong>no</strong> es factura electrónica a estos efectos. Se trata de un archivo con formato estructurado que el programa del cliente puede leer solo, enviado por una plataforma privada o por la solución pública de la Agencia Tributaria. Además, habrá que informar del <strong>estado de pago</strong>: cuándo se ha cobrado cada factura. Esto último es lo que busca la ley: que se cumplan los plazos de pago entre empresas.</p>
<h2>¿Y VeriFactu? No es lo mismo</h2>
<ul>
<li><strong>VeriFactu</strong> trata de cómo tu programa guarda las facturas: que no se puedan cambiar y, si eliges esa modalidad, que se envíen a Hacienda. Afecta a todas tus facturas, también a los tickets.</li>
<li><strong>La factura electrónica</strong> trata de cómo le llega la factura a tu cliente empresa. Solo afecta a las ventas a empresas y autónomos.</li>
</ul>
<p>El Real Decreto-ley 43/2026 ha llevado VeriFactu al mismo 6 de octubre de 2028 para que pymes y autónomos hagan un solo cambio.</p>
<h2>Qué hacer ahora</h2>
<ol>
<li><strong>Cuenta tus clientes empresa</strong> y cuántas facturas les haces al mes.</li>
<li><strong>Pregunta a tu proveedor de programa</strong> qué plan tiene para la factura electrónica y para VeriFactu.</li>
<li><strong>Empieza a registrar cuándo cobras</strong> cada factura. Será obligatorio informar de ello y, de paso, verás quién te paga tarde.</li>
</ol>
<p>Las fechas están en una orden recién estrenada: antes de decidir nada, confírmalas con tu gestoría o en la web de la Agencia Tributaria.</p>
'''
        + cierreFluix(
          'La facturación de Fluix ya cumple VeriFactu y guarda cuándo se cobra cada factura. Vamos incorporando la factura electrónica entre empresas según el calendario oficial, sin que tengas que cambiar de programa.',
          '/unete-guadalajara#planes',
          'Ver los planes de Fluix',
        )
        + '<p><small>Fuentes: Real Decreto 238/2026, Orden HAC/1028/2026 y Real Decreto-ley 43/2026. Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 5, anio: 2026, mes: 12, dia: 10, hora: 16, minuto: 30,
    titulo: 'Reservas que no vienen: cuánto te cuestan y 5 formas de evitarlas',
    slug: 'reservas-que-no-vienen-no-show',
    resumen: 'Una mesa vacía en diciembre es dinero que no vuelve. Por qué la gente no se presenta y cinco medidas que funcionan en restaurantes y peluquerías.',
    keywords: ['no show restaurante', 'reservas fantasma', 'evitar plantones', 'clientes que no se presentan'],
    etiquetas: ['Clientes y ventas', 'Reservas'],
    imagen: '1517248135467-4c7edcad34c4',
    html: r'''<p><strong>Cada reserva que no aparece es una mesa o una hora que podrías haber vendido.</strong> Según datos de TheFork, en 2025 alrededor del 3,3 % de las reservas en restaurantes españoles fueron «fantasma», y más de la mitad de los clientes que fallan dicen que fue por un olvido.</p>
<h2>Cuánto te cuesta</h2>
<p>Haz la cuenta con tus números. <strong>Ejemplo</strong>: un restaurante con 60 reservas a la semana, ticket medio de 32 € por persona y mesas de 2,5 personas. Si fallan 2 reservas por semana, son 160 € perdidos a la semana, más de 8.000 € al año. En una peluquería, una cita de tinte de 60 € perdida dos veces por semana son más de 6.000 € al año.</p>
<h2>1. Recordatorio automático</h2>
<p>Si más de la mitad de los plantones son olvidos, un mensaje el día antes es lo que más funciona. Corto, con la hora, y con un botón o un número para cancelar.</p>
<h2>2. Confirmación</h2>
<p>Para las reservas grandes o en días fuertes, pide que confirmen. Si no contestan, llama. Una reserva sin confirmar es una reserva en duda.</p>
<h2>3. Señal</h2>
<p>Para grupos, menús cerrados o servicios largos (un tinte, unas mechas), una señal pequeña cambia el compromiso. No hace falta que sea mucho: lo importante es que el cliente haya pagado algo.</p>
<h2>4. Lista de espera</h2>
<p>Cuando alguien cancela, que haya a quién avisar. En diciembre, una mesa liberada a las siete de la tarde se puede llenar si tienes a tres personas esperando.</p>
<h2>5. Una política clara y amable</h2>
<p>Escríbela en la web y en el mensaje de confirmación: hasta cuándo se puede cancelar sin coste y qué pasa con la señal si no se viene. Sin amenazas: la mayoría de la gente cumple cuando sabe las reglas.</p>
<h2>Y no olvides esto</h2>
<p>Que cancelar sea fácil. Si para cancelar hay que llamar a una hora en que no cogéis el teléfono, la gente simplemente no va.</p>
'''
        + cierreFluix(
          'Las reservas de Fluix mandan el recordatorio solas, dejan cancelar con un toque y pueden pedir señal (2 % + 0,25 € por cobro, sin cuotas extra). Las reservas llegan de tu web y de tu ficha en la app de clientes, sin comisión por cliente.',
          '/tu-web-reservas',
          'Ver cómo funcionan las reservas',
        )
        + '<p><small>Fuente de los datos de no-show: TheFork, verano de 2025, recogido por Vinetur.</small></p>',
  ),

  ArticuloCampana(
    numero: 6, anio: 2026, mes: 12, dia: 10, hora: 22,
    titulo: 'La semana fuerte de Navidad en la peluquería: agenda sin huecos',
    slug: 'agenda-peluqueria-navidad',
    resumen: 'Del 18 al 24 de diciembre todo el mundo quiere cita. Cómo repartir servicios largos y cortos, abrir horas extra con cabeza y llenar los huecos de última hora.',
    keywords: ['agenda peluquería navidad', 'citas peluquería', 'organizar agenda salón', 'horas extra navidad peluquería'],
    etiquetas: ['Peluquería y estética', 'Sectores'],
    html: r'''<p><strong>La semana antes de Nochebuena es la más llena del año en peluquería y estética.</strong> Y también la más caótica: llamadas que no se pueden coger, huecos de 20 minutos que no sirven para nada y clientas de siempre que se quedan sin cita. Con un poco de planificación se puede atender a más gente y acabar menos agotada.</p>
<h2>1. Abre la agenda pronto y avisa</h2>
<p>Abre las citas de Navidad a mediados de noviembre y díselo a tus clientas en el salón y por mensaje. Quien reserva pronto elige hora; quien deja para el día 23 se adapta a lo que queda.</p>
<h2>2. Bloques largos por la mañana, cortos por la tarde</h2>
<p>Los servicios largos (color, mechas, alisados) encajan mejor en las primeras horas, cuando hay más margen. Por la tarde, cortes, peinados y retoques, que se pueden encadenar. Así los huecos sueltos se llenan con servicios cortos.</p>
<h2>3. No dejes huecos de 15 minutos</h2>
<p>Ajusta la duración de cada servicio a lo que tardáis de verdad, no a lo que dice la tarifa. Si un corte de caballero son 25 minutos, no lo pongas a 30: en una jornada son varias citas más.</p>
<h2>4. Horas extra, con cabeza</h2>
<p>Si abres antes o cierras más tarde, decídelo con tiempo, apúntalo en el registro de jornada y pacta cómo se compensa: dinero o descanso en enero. Un equipo quemado el 24 rinde menos el 26.</p>
<h2>5. Lista de espera para las cancelaciones</h2>
<p>En diciembre siempre hay quien cancela. Si tienes una lista de clientas que quieren adelantar su cita, ese hueco se llena en minutos.</p>
<h2>6. Recordatorio el día antes</h2>
<p>Una cita perdida en esta semana no se recupera. Un recordatorio automático el día antes evita la mayoría de olvidos.</p>
<h2>7. Prepara enero antes de que acabe diciembre</h2>
<p>A quien viene en Navidad, ofrécele ya su siguiente cita para finales de enero. Es el mes más flojo y así empiezas con la agenda medio llena.</p>
'''
        + cierreFluix(
          'La agenda de Fluix deja que tus clientas reserven desde la web o la app a cualquier hora, con la duración real de cada servicio, recordatorio automático y señal si la quieres para los servicios largos.',
          '/tu-web-reservas',
          'Ver la agenda online',
        ),
  ),

  ArticuloCampana(
    numero: 7, anio: 2026, mes: 12, dia: 11, hora: 9,
    titulo: 'SMI 2027 a 1.286 €: cuánto te cuesta de verdad un empleado',
    slug: 'smi-2027-coste-empleado',
    resumen: 'El salario mínimo sube a 1.286 € brutos al mes en 14 pagas desde el 1 de enero de 2027. Del sueldo bruto al coste total para la empresa, con un ejemplo.',
    keywords: ['smi 2027', 'salario mínimo 2027', 'coste empleado empresa', 'cuánto cuesta un trabajador'],
    etiquetas: ['Normativa', 'Nóminas'],
    imagen: '1501139083538-0139583c060f',
    html: r'''<p><strong>Desde el 1 de enero de 2027 el salario mínimo interprofesional es de 1.286 € brutos al mes en 14 pagas</strong>, 18.004 € al año para una jornada completa. Pero eso es lo que cobra el trabajador en bruto: a la empresa le cuesta bastante más.</p>
<h2>Del bruto al coste de empresa</h2>
<p>Sobre el salario bruto, la empresa paga sus cotizaciones a la Seguridad Social. Para un contrato indefinido, aproximadamente:</p>
<ul>
<li><strong>Contingencias comunes</strong>: 23,60 %.</li>
<li><strong>Desempleo</strong>: 5,50 % (más en contratos temporales).</li>
<li><strong>FOGASA</strong>: 0,20 %. <strong>Formación profesional</strong>: 0,60 %.</li>
<li><strong>Mecanismo de Equidad Intergeneracional (MEI)</strong>: en 2027 sube al 1 % en total, del que la mayor parte la paga la empresa.</li>
<li><strong>Accidentes de trabajo</strong>: depende de la actividad; en hostelería y comercio suele estar en torno al 1,5 %.</li>
</ul>
<p>En total, la empresa paga alrededor de un <strong>31-32 % encima del bruto</strong>.</p>
<h2>Un ejemplo con números</h2>
<p>Cifras <strong>aproximadas</strong> para un contrato indefinido con el SMI de 2027:</p>
<ul>
<li><strong>Jornada completa</strong>: 18.004 € brutos al año + unos 5.700 € de cotizaciones = cerca de <strong>23.700 € al año</strong>, unos 1.975 € al mes de media.</li>
<li><strong>Media jornada</strong>: 9.002 € brutos + unos 2.850 € de cotizaciones = cerca de <strong>11.850 € al año</strong>.</li>
</ul>
<p>Las pagas extra se pueden prorratear en 12 meses; el coste anual es el mismo.</p>
<h2>Lo que también suma</h2>
<ul>
<li><strong>Convenio</strong>: muchos convenios de hostelería y comercio ya están por encima del SMI. Manda el que sea más alto.</li>
<li><strong>Vacaciones, festivos y bajas</strong>: los pagas aunque esa persona no esté. Cuenta con cubrirlos.</li>
<li><strong>Horas extra o complementarias</strong>, que deben ir en nómina y en el registro de jornada.</li>
</ul>
<h2>Qué revisar antes de enero</h2>
<ol>
<li>Que ninguna nómina quede por debajo del nuevo SMI en su parte proporcional.</li>
<li>Que tu convenio no tenga ya tablas nuevas para 2027.</li>
<li>Que tus precios cubren el nuevo coste: un 5 % más en personal se nota en el margen.</li>
</ol>
<p>Los porcentajes de cotización de 2027 pueden ajustarse cuando se publique la orden de cotización del año: compruébalos con tu gestoría.</p>
'''
        + cierreFluix(
          'Fluix calcula las nóminas con el SMI y las cotizaciones al día por 7 € por persona al mes, conectadas con el fichaje de tu equipo. Sabes lo que te cuesta cada persona antes de pagar.',
          '/unete-guadalajara#planes',
          'Ver los planes con nóminas',
        )
        + '<p><small>Revisado el 9 de diciembre de 2026. Cifras orientativas; confirma los tipos en la orden de cotización de 2027.</small></p>',
  ),

  ArticuloCampana(
    numero: 8, anio: 2026, mes: 12, dia: 11, hora: 16, minuto: 30,
    titulo: 'Bonos y tarjetas regalo: véndelos en tu web esta Navidad',
    slug: 'bonos-tarjetas-regalo-navidad',
    resumen: 'Un bono regalo es dinero por adelantado en el mes más caro del año y un cliente nuevo en enero. Qué vender, cómo cobrarlo y cómo canjearlo sin líos.',
    keywords: ['tarjeta regalo negocio', 'bono regalo peluquería', 'vender bonos online', 'regalo navidad restaurante'],
    etiquetas: ['Clientes y ventas'],
    html: r'''<p><strong>Mucha gente no sabe qué regalar, y un bono para el sitio de confianza resuelve el problema.</strong> Para tu negocio es dinero cobrado en diciembre y, muchas veces, un cliente nuevo que vendrá en enero, el mes más flojo.</p>
<h2>Qué vender</h2>
<ul>
<li><strong>Peluquería y estética</strong>: un servicio concreto (corte y peinado, limpieza facial) o un bono de 5 sesiones.</li>
<li><strong>Restaurantes</strong>: «cena para dos» con menú cerrado, o un importe (50 €, 100 €).</li>
<li><strong>Tiendas</strong>: tarjeta de importe libre para gastar en cualquier producto.</li>
</ul>
<p>Mejor pocos bonos y claros que diez opciones. Dos o tres bastan.</p>
<h2>Cómo cobrarlo</h2>
<p>Lo ideal es que se pueda comprar <strong>en tu web, a cualquier hora</strong>, y recibirlo al momento para imprimir o reenviar por WhatsApp. Muchos regalos se deciden el 23 por la noche. En el local, que también se pueda comprar en caja.</p>
<h2>Cómo canjearlo</h2>
<ul>
<li><strong>Código único</strong> en cada bono, para que no se pueda usar dos veces.</li>
<li><strong>Caducidad clara</strong> y razonable: seis meses o un año.</li>
<li>En los bonos de varias sesiones, <strong>que el cliente vea cuántas le quedan</strong>.</li>
</ul>
<h2>Y el IVA</h2>
<p>Hacienda distingue dos tipos. Si el bono es para un servicio concreto con un tipo de IVA conocido (un corte de pelo), el IVA se aplica al venderlo. Si es un importe para gastar en cosas con IVA distinto, se aplica al canjearlo. Pregunta a tu gestoría cómo anotarlo en tu caso.</p>
<h2>Tres ideas para vender más</h2>
<ol>
<li>Pon el bono en el mostrador y en el espejo, no solo en la web.</li>
<li>Añade un pequeño extra al bono de importe alto (un tratamiento, una copa).</li>
<li>Recuérdalo en los mensajes de confirmación de citas de diciembre.</li>
</ol>
'''
        + cierreFluix(
          'Con Fluix publicas bonos y tarjetas regalo en el catálogo de tu web, los cobras online y los canjeas desde el TPV. El cliente ve en la app las sesiones que le quedan.',
          '/tu-web-catalogo',
          'Ver el catálogo en la web',
        ),
  ),

  ArticuloCampana(
    numero: 9, anio: 2026, mes: 12, dia: 11, hora: 22,
    titulo: 'Bizum, tarjeta o efectivo: cuánto te cuesta cobrar con cada uno',
    slug: 'bizum-tarjeta-efectivo-coste-cobrar',
    resumen: 'Ninguna forma de cobro es gratis, tampoco el efectivo. Comisiones del datáfono y de Bizum para negocios y los costes ocultos del dinero en caja.',
    keywords: ['comisión datáfono', 'bizum negocios comisión', 'coste cobrar con tarjeta', 'límite pago efectivo'],
    etiquetas: ['Dinero y gestión'],
    html: r'''<p><strong>Cobrar siempre cuesta algo.</strong> La tarjeta cobra una comisión visible; el efectivo, unos costes que no salen en ningún extracto. Saber cuánto te cuesta cada uno te ayuda a negociar con el banco y a decidir qué aceptas.</p>
<h2>Tarjeta</h2>
<p>El banco te cobra un porcentaje por cada pago, y a veces un alquiler mensual del datáfono o un mínimo de facturación. Los porcentajes varían mucho según el banco y lo que factures: para un comercio pequeño suelen moverse <strong>entre el 0,3 % y el 1,5 %</strong>. Pide a tu banco el contrato del TPV y busca tres cosas: el porcentaje, la cuota fija y la permanencia.</p>
<h2>Bizum</h2>
<p>Bizum para comercios no es el Bizum entre amigos: lo contratas con tu banco como un medio de pago más, y el banco fija su comisión. Si un cliente te hace un Bizum a tu número personal, ese cobro hay que registrarlo igual en caja y en la factura.</p>
<h2>Efectivo</h2>
<p>Parece gratis, pero tiene costes:</p>
<ul>
<li><strong>Cambio</strong>: algunos bancos cobran por darte monedas o por ingresarlas.</li>
<li><strong>Tiempo</strong>: contar la caja, ir al banco, cuadrar.</li>
<li><strong>Descuadres y robos</strong>: cualquier diferencia sale de tu bolsillo.</li>
</ul>
<p>Y un límite legal: entre empresarios o profesionales no se pueden pagar en efectivo operaciones de <strong>1.000 € o más</strong>.</p>
<h2>Un ejemplo para comparar</h2>
<p>Con cifras <strong>de ejemplo</strong>: una cafetería que factura 6.000 € al mes con tarjeta y paga un 0,6 % más 10 € de cuota, gasta 46 € al mes en cobrar. Si contar y llevar el efectivo le lleva dos horas a la semana, eso también es dinero.</p>
<h2>Qué hacer</h2>
<ol>
<li><strong>Revisa el contrato del datáfono</strong> una vez al año y compara con otro banco.</li>
<li><strong>Acepta todos los medios</strong> que pidan tus clientes: perder una venta cuesta más que la comisión.</li>
<li><strong>Cuadra la caja cada día</strong>, separando efectivo, tarjeta y Bizum.</li>
</ol>
'''
        + cierreFluix(
          'El TPV de Fluix registra cada cobro según su forma de pago y te da el cierre de caja separado por efectivo, tarjeta y Bizum. Lo cuadras en un minuto.',
          '/unete-guadalajara#planes',
          'Ver el TPV en los planes',
        ),
  ),

  ArticuloCampana(
    numero: 10, anio: 2026, mes: 12, dia: 12, hora: 11,
    titulo: 'Esta Navidad, compra en tu barrio: a dónde va cada euro',
    slug: 'compra-en-tu-barrio-navidad',
    resumen: 'Cuando compras en el comercio de tu calle, una parte de ese dinero vuelve a tu ciudad en sueldos, proveedores e impuestos. Cuando compras fuera, mucho menos.',
    keywords: ['comprar en el barrio', 'comercio local guadalajara', 'compra local navidad', 'comercio de proximidad'],
    etiquetas: ['Barrio y comunidad'],
    imagen: '1504674900247-0877df9cc836',
    html: r'''<p><strong>Todos los euros cuestan lo mismo, pero no todos se quedan en el mismo sitio.</strong> Esta Navidad te proponemos mirar a dónde va lo que gastas.</p>
<h2>Cuando compras en el comercio de tu barrio</h2>
<p>Con lo que pagas, el comercio paga el sueldo de alguien que vive cerca, el alquiler del local, la gestoría de la esquina, el fontanero que le arregla el baño y, muchas veces, a proveedores de la zona. Una parte de ese dinero vuelve a gastarse en tu propia ciudad.</p>
<h2>Cuando compras en una gran plataforma de fuera</h2>
<p>Una parte se queda aquí (el repartidor, el IVA), pero la mayor parte se va: a la sede de la empresa, a sus almacenes y a sus accionistas. Y lo mismo pasa con muchas apps que usan los negocios: cada comisión por reserva o por pedido es dinero que sale de la ciudad.</p>
<h2>No se trata de sentirse culpable</h2>
<p>Comprar por internet es cómodo y a veces es la única opción. La idea no es dejar de hacerlo, sino acordarse del comercio de la esquina cuando lo tiene:</p>
<ul>
<li>El regalo que puedes comprar en la librería o la tienda de tu calle.</li>
<li>La cena de Navidad en el restaurante de siempre, reservando directamente con ellos.</li>
<li>El bono de la peluquería del barrio para tu madre.</li>
<li>El roscón de la panadería de la esquina.</li>
</ul>
<h2>Lo que ganas tú</h2>
<p>Calles con luz y con vida, alguien que te conoce y te aconseja, y negocios que siguen abiertos el año que viene. Eso no sale en ningún precio, pero se nota cuando falta.</p>
<h2>Un gesto que ayuda mucho</h2>
<p>Si reservas o pides, hazlo directamente con el negocio: por su web, su app o por teléfono. Cuando reservas a través de una plataforma, el negocio paga muchas veces una comisión por ti.</p>
'''
        + cierreFluix(
          'Fluix nace en Guadalajara para que el dinero de los negocios se quede en los negocios: reservas y pedidos sin comisión, y una app donde los vecinos encuentran los comercios de su ciudad.',
          '/unete-guadalajara',
          'Conoce Únete a Guadalajara',
        ),
  ),
];
