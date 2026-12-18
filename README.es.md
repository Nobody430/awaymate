# Awaymate ✈️

[English](README.md) · [Deutsch](README.de.md) · [Français](README.fr.md) · [Italiano](README.it.md) · **Español**

**Web:** <https://awaymate.ranobody.workers.dev> · **Pruébala:** [TestFlight](https://testflight.apple.com/join/daXXhRkg)

Un compañero de vuelos y viajes para iPhone (SwiftUI, iOS 17+). Sin suscripción y sin servicio central: cada persona usa
sus propias claves de API y puede gestionar sus viajes en el dispositivo. Si quieres, también puedes tener tu propio servidor push.

La app está disponible en alemán, inglés, francés, italiano y español.

> **Sobre el nombre:** la app se llamaba antes *Skylog*. Las carpetas, el target de Xcode, el bundle ID
> (`com.nobody430.skylog`) y las direcciones del servidor (`skylog-push`, `skylog-relay`) conservan el nombre antiguo para que
> las instalaciones y los datos existentes sigan funcionando.

- [La app de un vistazo](#la-app-de-un-vistazo)
- [Vuelos](#vuelos)
- [Notificaciones, Live Activity y widgets](#notificaciones-live-activity-y-widgets)
- [Viajes](#viajes)
- [Alojamientos y otras reservas](#alojamientos-y-otras-reservas)
- [Cómo llegar: rutas y trayectos](#cómo-llegar-rutas-y-trayectos)
- [La tarjeta "Ahora"](#la-tarjeta-ahora)
- [Diario de autocaravana](#diario-de-autocaravana)
- [Estadísticas](#estadísticas)
- [El mapa para rascar](#el-mapa-para-rascar)
- [Importar correos](#importar-correos)
- [Compartir con familia y amigos](#compartir-con-familia-y-amigos)
- [Conector para asistentes de IA](#conector-para-asistentes-de-ia)
- [Ajustes](#ajustes)
- [Primeros pasos](#primeros-pasos)
- [Claves y servicios](#claves-y-servicios)
- [Tu propio servidor push](#tu-propio-servidor-push-opcional)
- [¿Cada cuánto se actualizan los datos?](#cada-cuánto-se-actualizan-los-datos)
- [Dónde está la IA](#dónde-está-la-ia)
- [Privacidad](#privacidad)
- [Compilarla tú mismo](#compilarla-tú-mismo)
- [Estructura del código](#estructura-del-código)
- [Límites](#límites)
- [Compilación](#compilación)
- [Relay](#relay)
- [Seguridad](#seguridad)
- [Apoyar](#apoyar)
- [Licencia](#licencia)

## La app de un vistazo

Awaymate tiene cuatro pestañas en la parte inferior:

| Pestaña | Para qué sirve |
|---|---|
| **Viajes** | vuelos, alojamientos y trayectos que van juntos, en una sola cronología por viaje, con lista de equipaje, lista de tareas para casa e info del país. Si hoy hay un viaje en curso, se abre directamente. |
| **Vuelos** | todos los vuelos, primero los próximos, con el estado en directo. Toca uno para abrir su página. El **+** añade un vuelo. |
| **Estadísticas** | lo que suma todo eso, con el aspecto de un panel de salidas, y con el mapa para rascar de los países en los que has estado. |
| **Ajustes** | fuentes de datos y claves, buzón, notificaciones, compartir, conector, perfil, exportación de datos. |

Dos cosas funcionan desde cualquier parte de la app: **agitar el teléfono** abre la [tarjeta "Ahora"](#la-tarjeta-ahora), y los archivos
que compartes con Awaymate desde otras apps (PDF, imágenes, pases de Wallet) se adjuntan a un vuelo o se leen como una reserva.

La app tiene dos modos. El **modo sencillo** no necesita configuración ni claves; el **modo nerd** añade datos en directo de fuentes de pago,
la importación de correos y las funciones del servidor. Consulta [Primeros pasos](#primeros-pasos).

## Vuelos

### Añadir un vuelo

- **Por número de vuelo y fecha** (modo nerd, o con una invitación): la app busca el vuelo. Un número que se
  vuela en varios tramos el mismo día (p. ej. ZRH→GRU y GRU→EZE) muestra todos los tramos para elegir.
- **A mano** (siempre): escribe la ciudad, elige el aeropuerto, introduce las horas. Se entienden los nombres de ciudades en alemán
  ("Mailand", "Genf").
- **Desde el calendario del iPhone:** las entradas que contienen un número de vuelo se ofrecen para importar. Una entrada con los dos
  aeropuertos se toma tal cual; las demás se comprueban con la fuente de datos de vuelo.
- **Desde correos:** consulta [Importar correos](#importar-correos).
- **Desde texto pegado o un PDF:** las confirmaciones de reserva se leen igual que los correos.
- **Desde una exportación JSON** de esta app.

Dos entradas del mismo vuelo se reconocen y se unen en una; las notas, el asiento y el código de reserva se conservan.

### La página del vuelo

La página muestra lo que importa en la fase actual y deja el resto detrás de "Mostrar más":

| Fase | Lo que aparece arriba |
|---|---|
| Antes del día de viaje | horas, reserva, documentos, el viaje al que pertenece |
| El día de viaje | cuándo salir, terminal, puerta, mostrador de facturación, el avión que llega, condiciones en el aeropuerto |
| En el aire | posición en directo en el mapa, llegada estimada, altitud y velocidad |
| Después de aterrizar | cinta de equipaje, el camino al alojamiento |

Siempre se muestran: el estado, el retraso y las horas programada / prevista / real en la **hora local del aeropuerto**.

Detalles de la página:

- **Estado** con un "Rodaje" aparte entre la salida de la puerta y el despegue; "Despegado" solo después de levantar el vuelo. Un
  estado nunca retrocede porque una fuente más lenta siga informando del anterior.
- **Puerta, terminal, mostrador de facturación, cinta de equipaje.** Las puertas se comprueban con una segunda fuente poco antes de
  la salida; aparece un aviso cuando las fuentes no coinciden.
- **"Horas en detalle":** salida de la puerta, rodaje, despegue, aterrizaje, llegada a la puerta, tiempo de vuelo.
- **"¿Dónde está mi avión?":** el vuelo anterior del avión y los vuelos previos a ese, con una estimación de si hay
  tiempo suficiente para la rotación.
- **Tarjeta de conexión** con el tiempo de escala y una advertencia cuando va justo.
- **Posición en directo.** Las posiciones inverosímiles (muy lejos de la ruta, o el marcador 0°/0°) no se dibujan; el avión se
  muestra entonces en su lugar estimado, mientras la altitud y la velocidad siguen visibles.
- **Registro de cambios** por vuelo: cada cambio de puerta, hora y estado con su hora.
- **"Gestionar reserva":** copia el código de reserva y abre una búsqueda de la página de reservas de la aerolínea.
- **Documentos:** tarjeta de embarque, confirmación de reserva, cualquier PDF o imagen. El día de viaje aparecen arriba como
  "Abrir tarjeta de embarque". Se guardan solo en el iPhone y desaparecen con el vuelo cuando lo eliminas; si un vuelo se
  cambia por otro, pasan al nuevo vuelo.
- **Información del destino:** hora local, diferencia horaria, tiempo a la llegada, tipo de cambio, enchufes. El tipo
  de cambio parte de tu moneda: la de la región del iPhone, o la elegida en Ajustes → Casa.
- **Condiciones en el aeropuerto de salida:** el tiempo a la hora de salida y los retrasos notificados (leves / importantes, con el motivo).
- **Tren y autobús** desde y hasta tu parada de casa (Suiza).
- **Compensación según el Reglamento UE 261/2004:** una valoración y un texto de reclamación en alemán o inglés. Si no se conoce la distancia del vuelo, la app indica el rango (de 250 a 600 €) en lugar de un importe fijo.
- **Cambios de reserva:** cuando un correo nuevo sustituye un vuelo, la app pregunta "sustituye al vuelo … – ¿reemplazar?".
- **Una cancelación errónea** se deshace en la página del vuelo: ⋯ → "Al final no está cancelado" vuelve a consultar
  la fuente de datos. Si los datos de vuelo vuelven a listar como programado un vuelo que constaba como cancelado, la app te lo dice
  en lugar de recuperarlo en silencio.

## Notificaciones, Live Activity y widgets

- **Cambios:** cambio de puerta, nueva hora de salida (incluidos los retrasos que van creciendo poco a poco y los que los datos de vuelo solo muestran en la hora de llegada), avión anterior despegado / aterrizado / con retraso,
  despegue, aterrizaje, cinta de equipaje, cancelación.
- **Recordatorios:** 3 h y 45 min antes de la salida (el segundo espera mientras tu avión aún está llegando), 20 min antes del aterrizaje, "hacia el alojamiento" después de aterrizar, y "hora de
  salir hacia el aeropuerto" 20 minutos antes de que tengas que irte (cuando se conoce el camino desde el alojamiento).
- **Tres días antes de un viaje** un recordatorio indica lo que aún queda pendiente en la lista de equipaje y en la lista de tareas para casa.
- **Los recordatorios siguen el plan.** Al borrar un vuelo desaparecen todos sus recordatorios, también los dos del
  alojamiento. Al añadir, cambiar o borrar un alojamiento, la app vuelve a planificar los recordatorios de alojamiento
  de todos los vuelos próximos, para que ninguno nombre un alojamiento que ya no existe. En cada arranque la app quita
  los recordatorios cuyo vuelo ya no existe, ha pasado o fue cancelado; cuántos eran figura en el registro de diagnóstico.
- **Live Activity** en la pantalla de bloqueo y en la Dynamic Island: cuenta atrás, puerta, retraso por aeropuerto, avión anterior.
  Puede empezar sola cuatro horas antes de la salida.
- **Widgets:** pantalla de inicio (pequeño, mediano) y pantalla de bloqueo (una línea encima del reloj, un bloque debajo). Hay dos: **Próximo vuelo** (cuenta atrás, puerta, estado) y **Cuenta atrás del viaje**: cuántos días faltan para el próximo viaje y, durante un viaje, en qué día estás («Día 17 de 42») con una barra de progreso; en la pantalla de bloqueo también como un pequeño anillo.

Sin tu propio servidor, las actualizaciones llegan mientras la app está abierta o cuando iOS la deja funcionar en segundo plano ("modo
viaje"). Con [tu propio servidor push](#tu-propio-servidor-push-opcional) llegan al instante.

## Viajes

Un viaje es un periodo con un nombre. Todo vuelo, alojamiento y trayecto cuyas fechas caen dentro de él le pertenece; no hay que
asignar nada a mano.

- **Los viajes se crean solos.** Los vuelos que van juntos se convierten en un viaje: un vuelo nuevo amplía el viaje abierto cuando
  sale de donde aterrizó el último. Otras sugerencias aparecen en la parte superior de la pestaña Viajes; el **+** crea un viaje
  a mano. Un viaje que borras no vuelve solo; solo un vuelo nuevo crea otro.
- **La cronología** ("Itinerario") muestra vuelo, alojamiento, vuelo, alojamiento … en orden. Entre dos paradas muestra el camino desde la
  anterior (aeropuerto → alojamiento, alojamiento → alojamiento, alojamiento → aeropuerto) con los tiempos en transporte público, en taxi y a pie. Durante el viaje, lo ya pasado queda plegado («Mostrar entradas pasadas» lo recupera) y la página baja hasta lo siguiente.
- **Avisos:** noches sin alojamiento, alojamientos que se solapan, otro aeropuerto para el siguiente vuelo, llegadas muy tardías o muy
  tempranas, un pasaporte que caduca en menos de seis meses. Los trenes, autobuses y ferris cuentan como cobertura de una noche. Marca un aviso leído y desaparece; «Mostrar los avisos leídos» lo recupera.
- **Notas:** texto libre por viaje, plegado por defecto, con negrita, cursiva y enlaces.
- **Plan de viaje y lugares:** un plan día a día de visitas, comidas y actividades. Tu asistente lo escribe a través
  del conector, con el nombre y la dirección de cada lugar; también puedes añadir lugares tú mismo buscándolos.
  - **Hoy arriba:** los puntos de hoy, el más cercano primero, cada uno con la distancia desde donde estás y botones de
    **Uber**, **Ruta** y **Ver** (abre Google Maps en ese lugar). «Hoy» en cualquier otro punto lo trae a hoy; deslizando lo mueves a otro día o lo borras. Lo
    hecho se marca y baja al final.
  - **Dónde está un lugar lo dice el mapa, nunca el asistente.** El iPhone busca cada punto por nombre y dirección
    cerca del alojamiento de ese día o, si no hay, en la misma parte del mundo; unos pocos cada vez, así que un plan
    largo se completa en unos segundos. La línea bajo el punto muestra lo que encontró el mapa; ahí va el viaje. Un lugar
    que el mapa no conoce no tiene botón de Uber sino «Lugar no encontrado: toca para buscar», donde eliges el
    resultado correcto.
  - **No todo es un lugar.** El plan también contiene cosas por hacer y recordatorios (tipo «task» o «note», añadidos
    por el asistente o con «Añadir tarea»). Se marcan y se mueven como el resto, pero no se buscan en el mapa. Solo se
    busca lo que tiene dirección, o es una visita, una comida, una tienda o una salida nocturna.
  - Cuando el asistente reescribe el plan, los puntos que conservan su título conservan su marca y su lugar.
  - La [tarjeta "Ahora"](#la-tarjeta-ahora) lista los lugares de hoy pendientes, cada uno con un botón de Uber; al tocar el nombre se abre el lugar en Google Maps, y el círculo delante lo marca como hecho (como en el plan; tocar de nuevo lo deshace).
- **Lista de equipaje:** agrupada por categorías (documentos, salud, tecnología, ropa, higiene, otros), con el progreso. Los elementos
  marcados "por día" se cuentan según la duración del viaje. "Todo guardado" lo marca todo con un toque. Un PDF para imprimir
  tiene casillas para marcar. Los viajes nuevos empiezan con tu lista personal del perfil de viaje.
- **Antes de salir:** una lista de tareas para casa (correo postal, plantas, congelador, órdenes permanentes …) en tres grupos (con tiempo, en la
  semana anterior, el día de la salida). Crece con la duración del viaje y con los viajes al extranjero; también como PDF.
- **Info del país:** por cada país del viaje, números de emergencia, enchufes, moneda y tipo de cambio, diferencia horaria,
  propinas. Todo menos el tipo de cambio funciona sin conexión.
- **Duración del viaje** en días y noches, para calcular medicación y ropa. El primer y el último día de un viaje son días del calendario: siguen siendo los mismos cuando vuelas a otra zona horaria. Un vuelo pertenece al viaje en cuyos días despega; cuenta el día en el aeropuerto de salida.
- **Plan del día de viaje:** estar en el aeropuerto, entrega de equipaje, embarque, salida, aterrizaje, equipaje, con un margen automático.
- **Compartir:** una página en directo del viaje (con tu propio servidor) y un archivo de calendario (.ics) para quienes no usan la app. La página del viaje muestra dónde estás (el día de un cambio de alojamiento cuenta el anterior hasta que el vuelo ha salido, sin vuelo hasta el mediodía) y cuánto llevas de viaje, las cifras de un vistazo, todos los vuelos en un mapa (se carga solo al tocarlo, porque viene de otros proveedores; igual en la página de un vuelo) y el viaje día a día; lo que ya pasó se pliega pieza por pieza (también el vuelo de hoy una vez aterrizado y el alojamiento que has dejado). De un alojamiento muestra el nombre y la ciudad, nunca la dirección ni el código de la puerta. Aparece en el idioma del navegador (en inglés si no es uno de los cinco); abajo se puede cambiar el idioma.
- **Hablarlo con un asistente:** un botón en la página del viaje abre Claude, ChatGPT o Gemini (a tu elección) con un breve resumen del viaje: fechas, vuelos, nombres y lugares de las reservas, nunca códigos, direcciones ni notas. El chat transcurre en la app del asistente con tu cuenta allí; Awaymate no necesita ninguna clave para ello. Claude y ChatGPT reciben el resumen como primer mensaje; para Gemini queda en el portapapeles, listo para pegar. Puedes guardar el enlace del chat de cada viaje, y el botón vuelve a abrir el mismo chat (se guarda solo en ese teléfono).

### Perfil de viaje

Diez preguntas sobre medicación, alergias, ayudas, dispositivos y lo que nunca puede faltar, que respondes escribiendo o con la
voz. De las respuestas sale la lista de cosas que van en cada lista de equipaje; se añaden cargadores y cables para
los dispositivos indicados. El perfil también guarda la fecha de caducidad del pasaporte y un texto libre "sobre mí". Puedes rellenarlo
a mano o lo puede rellenar tu asistente a través del conector.

## Alojamientos y otras reservas

Una reserva es un alojamiento (hotel, apartamento), un coche de alquiler, un tren, un autobús, un ferri o una actividad. Las reservas vienen de correos,
de un PDF compartido, de tu asistente, o se introducen a mano en un viaje ("Añadir alojamiento o reserva").

- **Editar:** toca una reserva para abrir su página: nombre, lugar, dirección, fechas, código de reserva, plataforma, enlace a la reserva.
  Desliza para eliminar.
- **Una reserva introducida dos veces:** la app une los duplicados en uno. Dos entradas son la misma cuando comparten
  código de reserva y sus fechas se tocan, cuando el nombre y el lugar coinciden con una entrada con un día de diferencia como máximo, o cuando un alojamiento
  tiene exactamente la misma entrada y la misma salida en la misma ciudad y los nombres comparten una palabra significativa (un correo trae el
  título original del anuncio, otro uno traducido). Dos códigos de reserva distintos son dos reservas (dos noches reservadas una tras otra, un billete de ida y otro de
  vuelta), salvo en un alojamiento con exactamente las mismas noches: el número propio del hotel junto al del portal. Si un correo posterior mueve un alojamiento o un coche de alquiler a fechas totalmente distintas, la entrada existente se mueve en lugar de crearse una segunda, siempre que el correo cite el código de reserva y solo una entrada encaje.
- **Nota de acceso:** cómo entrar: código de la puerta, caja de llaves, la nota del anfitrión. Se muestra en letras grandes en la página de la
  reserva y en la [tarjeta "Ahora"](#la-tarjeta-ahora). Nunca forma parte de la página compartida del viaje. Se guarda en
  el llavero del iPhone, no en el archivo de reservas de la app ni en el servidor push. El texto no se puede
  seleccionar; «Copiar el acceso» lo copia de modo que se queda en este teléfono y desaparece a los diez minutos. El código en sí solo aparece tras Face ID (o el código del iPhone) y sigue visible cinco minutos o hasta que sales de la app; se puede desactivar en Ajustes. En un iPhone sin código sigue oculto y la app explica por qué.
- **Tarjeta de dirección:** nombre y dirección en letras grandes para enseñársela a un conductor; funciona sin conexión.
- **Tiempo:** para cada alojamiento, la previsión de sus días en palabras ("de 16 a 29 grados, apenas lluvia") y día a día.
- **Calendario:** los alojamientos y los vuelos se pueden escribir en el calendario del iPhone y allí se mantienen actualizados. Si dos de
  tus dispositivos escriben en el mismo calendario, el segundo toma la entrada que ya está en lugar de crear un duplicado.

## Cómo llegar: rutas y trayectos

Toda ruta y todo trayecto empieza **donde está el teléfono en ese momento**, no donde el plan dice que deberías estar.

- **App de mapas:** Google Maps o Mapas de Apple, elegida en los ajustes; Google Maps es la opción por defecto cuando está instalada.
- **Ruta:** desde la página de un alojamiento, desde la cronología o desde la tarjeta "Ahora".
- **Uber:** el destino solo se rellena cuando es seguro. En un alojamiento con dirección, se quitan el apartamento y el piso
  ("Depto 808"), se busca la dirección de la calle y el resultado solo se usa si el mapa devuelve esa misma
  calle y ese mismo número. Si no, Uber se abre sin destino, la dirección queda en el portapapeles y una
  notificación te dice que la pegues. Un alojamiento sin dirección no ofrece ningún trayecto. Si el mapa confirmó el destino, no la dirección misma, queda escrito
  en el registro de diagnóstico.
- **Bolt, Cabify, DiDi, inDrive, FREE NOW:** se abren con la dirección de destino en el portapapeles. Tocar un trayecto en la cronología (al aeropuerto, al alojamiento) ofrece también la ruta y todas las apps de transporte; un vuelo que solo lleva códigos de aeropuerto recibe la ubicación del aeropuerto de la lista incluida o, si no está en ella, de los datos de vuelo en directo (FlightAware o AeroDataBox, una vez por aeropuerto).
- **El botón Taxi** del plan, de la tarjeta "Ahora" y del menú de un alojamiento los ofrece todos; Uber recibe el destino,
  los demás la dirección para pegar.
- **Cuándo salir** hacia el aeropuerto: la salida menos el tiempo que has elegido para estar en el aeropuerto, menos el camino desde el alojamiento,
  menos diez minutos de reserva.
- **Un vistazo al lugar:** «Ver» en un lugar del plan, o «Ver en Google Maps» en el menú de un alojamiento (pulsación
  larga), abre Google Maps en ese lugar: fotos, horarios, reseñas.

## La tarjeta "Ahora"

Agita el teléfono con la app abierta y una tarjeta muestra lo que toca en ese momento:

| Situación | La tarjeta muestra |
|---|---|
| Un vuelo en las próximas 24 horas | hora de salida, puerta y terminal en letras grandes, estado |
| Un vuelo en el aire | hora de aterrizaje, cinta de equipaje si se conoce |
| Aterrizado en las últimas cuatro horas | cinta de equipaje en letras grandes, y el alojamiento en el que entras después de este vuelo |
| Ningún vuelo, pero un alojamiento hoy | el alojamiento de hoy |

Para un alojamiento, la tarjeta muestra la nota de acceso en letras grandes (con «Copiar el acceso»), la dirección y botones para Uber y para una ruta desde
donde estás. Si no toca nada, agitar no hace nada.

iOS no deja que ninguna app note una sacudida mientras no está en pantalla. Para eso existe la acción **"Mostrar ahora"** en la
app Atajos: ponla en el botón de acción o en un doble toque en la parte trasera del teléfono
(Ajustes → Accesibilidad → Tocar → Toque posterior) y la tarjeta se abre desde cualquier sitio. El enlace `awaymate://now` hace lo mismo.

## Diario de autocaravana

Para viajar en autocaravana, donde no hay correos de reserva que leer.

- **"Esta noche aquí"** (Viajes → **+** → "Esta noche aquí (camping)"; una vez registrada la primera noche, un botón grande en la parte superior de
  la pestaña Viajes): la app toma la posición del teléfono, sugiere lugar y nombre, y guarda la noche como camping,
  área de autocaravanas o acampada libre, con una nota opcional.
- **Quedarse más:** si el teléfono sigue a menos de 300 metros del lugar de la noche anterior, la entrada se alarga una noche
  en vez de crear una nueva.
- **El trayecto:** del lugar anterior al nuevo, la app pide al mapa la ruta en coche y guarda
  los kilómetros y el tiempo. Es la ruta que sugiere el mapa, no la que se condujo de verdad; los desvíos no se incluyen.
- **Inicio del viaje:** la primera noche de un viaje pregunta de dónde saliste, para que cuente el primer tramo. El lugar se
  recuerda para el siguiente viaje.
- **El viaje:** las noches pertenecen al viaje que cubre ese día; si no hay ninguno, la app crea uno ("De viaje
  noviembre de 2026") y lo alarga noche a noche.
- **Terminar un viaje:** "Terminar el viaje de camping" cierra el viaje con la última noche registrada; la siguiente noche que registres empieza un
  viaje nuevo. Un viaje también termina sin más cuando no se registran más noches.
- **En el viaje:** una sección "Camping" resume noches, sitios y kilómetros, enumera cada sitio para abrirlo y cambiarlo,
  elimina deslizando y añade a mano una noche de un día pasado.
- **En las estadísticas:** noches por tipo de sitio, países, kilómetros conducidos, tramo más largo y tramo medio.

Las noches añadidas a mano no tienen posición guardada: no se calcula ningún trayecto para ellas y no encienden ningún país en el mapa.

## Estadísticas

La pestaña Estadísticas tiene dos partes, que se cambian arriba, con el aspecto de un panel de salidas. Los chips de año y "Contar
los planificados" se aplican a las dos.

**Vuelos**

| Sección | Qué muestra |
|---|---|
| Cantidad | número de vuelos en un panel de láminas |
| Mapa para rascar | consulta [El mapa para rascar](#el-mapa-para-rascar) |
| Distancia | kilómetros, tiempo en el aire, vueltas a la Tierra, parte del camino a la Luna |
| Récords | vuelo más largo y más corto, aeropuerto más al norte / al sur / al este / al oeste, más vuelos en un día, mayor retraso |
| Países | códigos de país como sellos, aeropuertos y, con un año elegido, los países nuevos de ese año |
| Hábitos | día de la semana favorito, parte de las salidas por la mañana / de día / por la tarde / de noche, vuelos por mes del año |
| Lo más frecuente | aerolíneas, aeropuertos, rutas |
| Puntualidad | parte de las llegadas con menos de 15 minutos de retraso, tiempo perdido por retrasos, la aerolínea más puntual (con al menos tres vuelos) |
| Aviones | número de tipos, el mismo avión (por matrícula) en el que has volado más de una vez, tipos más frecuentes |
| Resumen | una imagen con las cifras principales para compartir |

Los vuelos cancelados nunca cuentan. Un vuelo pertenece al año que rige en el aeropuerto de salida.
En los vuelos sin horas conocidas, el tiempo en el aire se estima a partir de la distancia.

**De viaje**

| Sección | Qué muestra |
|---|---|
| Cantidad | noches fuera en un panel de láminas |
| Alojamientos | número, parte del año elegido, duración media, estancia más larga, noches por mes |
| Reservado en | noches por plataforma de reserva |
| Ciudades | ciudades por noches |
| En autocaravana | consulta [Diario de autocaravana](#diario-de-autocaravana) |
| Viajes | número de viajes, viaje más largo |
| En tierra | trayectos en tren, trayectos en autobús, ferris, días de coche de alquiler |
| Qué se cuenta | cada entrada contada, para abrirla y corregirla o eliminarla |

Solo se cuentan los alojamientos y trayectos que **están dentro de uno de tus viajes**. Los correos también traen reservas de otras personas o
que nunca se usaron; fuera de un viaje eran invisibles y no se podían corregir, así que ya no cuentan.

**El resumen del año**

A partir del 1 de diciembre aparece arriba en la pestaña Estadísticas un banner "Tu año de viajes …". En enero muestra el año
que acaba de terminar, y para cualquier año anterior aparece en cuanto eliges el chip de ese año. Abre una serie de tarjetas a
pantalla completa para ir pasando: toca a la derecha para la siguiente, a la izquierda para la anterior, desliza hacia abajo para
cerrar.

| Tarjeta | Qué muestra |
|---|---|
| Inicio | el año, primer y último vuelo |
| Vuelos | número de vuelos, cuántos están aún previstos, mes más intenso, más vuelos en un día, vuelos por mes |
| Distancia | kilómetros, tiempo en el aire, media por vuelo, kilómetros por día del año, vuelos de más de 4000 km |
| Dicho de otro modo | la distancia en comparaciones: vueltas a la Tierra, a pie, en bici, la estación espacial, la Luna o maratones |
| Rutas | las rutas y los aeropuertos del año en el mapa de puntos |
| Sobre las nubes | el tiempo en el aire en partidos de fútbol, películas, noches de sueño y como parte del año |
| Países | número de países, sus códigos como sellos, los países nuevos de ese año, continentes |
| Viaje en el tiempo | cuántas horas se adelantó y se atrasó el reloj, el mayor salto, lo que queda en total |
| Récords | vuelo más largo y más corto, aeropuerto más al norte / al sur / al este / al oeste, mayor retraso |
| Curiosidades | salida más temprana y más tardía, pausa más larga en tierra, salidas antes de las 7, vuelos nocturnos, fin de semana, viernes 13 |
| Lo más frecuente | aerolínea, aeropuerto, ruta, tipo de avión, día preferido |
| Puntualidad | parte de las llegadas con menos de 15 minutos de retraso, tiempo perdido por retrasos, mayor retraso |
| Huella | el CO₂ de los vuelos como estimación aproximada (solo CO₂, un asiento en turista), comparado con árboles, un viaje en coche y hamburguesas con queso |
| De viaje | noches fuera, parte del año, viajes, viaje más largo, estancia más larga, ciudades, noches en autocaravana |
| Tu tipo de viajero | lo que el año dice de ti, por ejemplo madrugador, noctámbulo, profesional del largo recorrido o explorador |
| Resumen | las cifras principales del año en una sola tarjeta |

Las tarjetas con comparaciones acaban con una frase que puede cambiar de un año a otro.

El resumen trata del año entero: los vuelos y las noches **aún previstos cuentan siempre**, esté como esté "Contar los
planificados"; los vuelos cancelados nunca. Una tarjeta se omite cuando no hay nada que decir (la puntualidad, por ejemplo,
necesita tres vuelos con horas conocidas). Cada tarjeta se puede compartir como imagen con el formato de una pantalla de
teléfono (1080 × 1920).

## El mapa para rascar

El mundo como una cuadrícula de puntos, en la parte superior de las estadísticas de vuelos. Cada país en el que has estado está encendido.

- **Solos** se encienden los países de tus vuelos (siguiendo el filtro de año) y los de las noches en autocaravana registradas
  con una posición.
- **A mano:** toca un país; aparece su nombre con el botón "Ya estuve". Es para los países a los que no lleva ningún vuelo de
  la app. Una marca se puede volver a quitar. Las marcas hechas a mano están siempre encendidas, sea cual sea el año elegido.
- **Desde una lista:** «Elegir países de la lista» abre todos los países por continente, con un campo de búsqueda: más
  fácil que acertar un país pequeño en el mapa. Los países que ya iluminan tus vuelos y noches están marcados y siguen así.
- **Desde Google Maps:** "Importar desde Google Maps" lee una exportación de la cronología de Google Maps (Google Maps →
  foto de perfil → Ajustes → Contenido personal → Exportar datos de la cronología → guardar en Archivos) y ofrece los países
  encontrados. Solo se usan los lugares en los que te quedaste, no los recorridos entre ellos, así que un vuelo no enciende los países que
  sobrevoló. El archivo se lee en el teléfono y no se guarda.
- Las rutas son líneas de puntos, los aeropuertos cuadraditos, los sitios registrados anillos, un vuelo en el aire un punto brillante.
- Debajo del mapa: "x de 195 países" con la parte del mundo, y los continentes.
- Un doble toque cambia entre el mundo entero y la parte en la que están tus datos.

## Importar correos

En el modo nerd, con un buzón conectado:

- **Buzón:** cualquier buzón por IMAP (dirección y contraseña; Gmail, iCloud y Yahoo con una contraseña de aplicación), o inicia sesión
  con una cuenta de Microsoft. Los correos solo se leen, nunca se modifican ni se marcan como leídos.
- **Qué se encuentra:** vuelos (confirmaciones, cambios, cancelaciones, correos de facturación, tarjetas de embarque) y reservas
  (alojamientos, coches de alquiler, trenes, autobuses, ferris, actividades).
- **Reservas de quién:** con tu nombre introducido, solo se toman las reservas en las que tú eres pasajero o huésped; los correos reenviados
  dirigidos a otra persona se dejan fuera.
- **Solo cuenta lo que confirma un proveedor.** Los correos que escribiste tú (enviados, borradores) no se leen, y un
  correo que solo pide algo –una solicitud de cambio, un mensaje a la aseguradora– no es ni una reserva ni una
  cancelación.
  Con una cuenta de Microsoft también se deja fuera la carpeta de correo no deseado, y la comprobación automática se
  salta además los correos eliminados.
- **Sin una clave de IA** solo se reconocen los vuelos, gratis. **Con una clave de IA** (Claude u OpenAI) el texto de los
  correos que parecen de viaje lo lee la IA, que también encuentra alojamientos y trayectos. Los nombres se toman tal como están escritos, sin traducir.
- **El acceso:** con una clave de IA, la app encuentra el acceso de un alojamiento (código de puerta, caja de llaves) en el
  correo de reserva. Nunca lo guarda por sí sola: espera en el alojamiento como propuesta («De un correo») hasta que
  lo hayas visto y confirmado con «Guardar la nota»; un correo puede venir de cualquiera. El texto del correo va,
  código incluido, al proveedor de IA que elegiste.
- **Los correos no pueden borrar ni cambiar sin más:** un código de reserva solo cuenta si está en el propio correo. Un
  correo de cancelación solo cancela un vuelo o quita un alojamiento si nombra el código de esa reserva; sin él, recibes
  una notificación para que lo compruebes con la aerolínea (lo mismo vale para un vuelo sin código de reserva guardado, por ejemplo uno añadido a mano; un vuelo tomado de un correo conserva el código de ese correo). Un alojamiento con nota de acceso se marca como cancelado,
  nunca se quita. Un correo de cambio solo sustituye un vuelo con el código de reserva completo y coincidente, y un
  correo posterior solo cambia las fechas o el nombre de un alojamiento guardado con el código coincidente; si no, solo
  rellena lo que estaba vacío. Un correo con otro código de reserva para exactamente el mismo alojamiento se anota: si más tarde
  se cancela el código guardado, el alojamiento sigue con el código nuevo (has reservado de nuevo), y la notificación lo
  dice. Un alojamiento que se vuelve a reservar tras su cancelación entra como reserva nueva. La noticia de una cancelación o de un cambio solo se cree si viene de un correo que la IA
  leyó por separado, no de uno leído junto con otros.
- **Comprobación automática** en segundo plano, y un botón que comprueba al momento o vuelve a leer los últimos 30 días
  (lo que también recupera un vuelo que borraste por error). Un buzón muy lleno se lee por rondas: primero los 250
  correos más recientes, los más antiguos en las comprobaciones siguientes, hasta que no quede nada.
- **Robustez:** un correo ilegible no bloquea a los demás; un correo que ha fallado dos veces no se vuelve a enviar.

## Compartir con familia y amigos

- **Mensaje de estado** de un vuelo, como texto.
- **Vuelo o plan de viaje como PDF.**
- **Archivo de calendario** (.ics) de un viaje.
- **Enlace de estado** (con tu propio servidor): una página en el navegador, sin necesidad de la app, en el idioma de quien la recibe: horas
  con retraso, puerta, terminal, cinta de equipaje, mapa en directo con la posición del avión, y altitud, velocidad y distancia
  restante durante el vuelo. Debajo está el **historial**: cada notificación que el servidor ha enviado sobre este vuelo
  (puerta, nueva hora de salida, embarque, salida de la puerta, despegue, aterrizaje, cinta de equipaje, cancelación),
  con su hora, la más reciente arriba. El enlace no se puede adivinar, se puede revocar, termina cuando borras el vuelo y
  caduca solo un día después del aterrizaje.
- **Enlace del viaje** (con tu propio servidor): una página para un viaje entero con todos los vuelos y alojamientos en orden, dónde está
  el viajero en este momento, y la página en directo de cada vuelo. Muestra los nombres, las ciudades y las fechas de los alojamientos: ni
  direcciones, ni códigos de reserva, ni notas de acceso. El enlace termina cuando borras el viaje, y caduca solo un
  día después del último día del viaje.
- **Invitaciones** (con tu propio servidor): invita a alguien con un enlace (`awaymate://invite?…`). Su app busca entonces
  vuelos, muestra el estado en directo y recibe notificaciones a través de tu servidor y tus claves, sin nada que configurar por
  su parte. Un límite mensual por persona protege tu cuota; una invitación se puede retirar.
  El enlace pregunta primero: la app muestra a qué servidor irían los vuelos. Una invitación vale para tres teléfonos como máximo.
- **Sincronización entre tus propios dispositivos** (con tu propio servidor): los vuelos, los viajes y las reservas son
  los mismos en el iPhone y en el iPad. El perfil personal solo se sincroniza con «Sincronizar también el perfil
  personal» activado (desactivado por defecto, se ajusta en cada dispositivo). Los documentos, las claves y las notas de
  acceso no se transfieren.

## Conector para asistentes de IA

Con tu propio servidor y la sincronización de dispositivos activada, Claude, ChatGPT u otro asistente puede trabajar con tus datos
de viaje a través de un endpoint MCP.

- **Desactivado hasta que lo actives** (Ajustes → conector). Tú pones una contraseña del conector; un asistente inicia sesión con ella
  una vez (OAuth). Puedes cerrar la sesión de todos los asistentes en cualquier momento; una contraseña nueva (de 10 a 200 caracteres) hace lo mismo. Aunque la sincronización entre dispositivos esté desactivada, en esta página puedes desactivar el conector. Conceder más a un asistente (escritura, datos personales) también cierra la sesión
  de todos: nadie obtiene nuevos derechos sin volver a iniciar sesión. La página de inicio de sesión nombra los
  derechos, incluidos los datos personales con datos de salud.
- **Leer:** viajes, vuelos, reservas con sus direcciones, lista de equipaje, lista de tareas; el perfil solo con
  "Compartir códigos" activado y si el perfil se sincroniza.
- **Escribir** (solo si lo permites): añadir, cambiar y eliminar reservas, viajes y vuelos; escribir el plan de viaje; marcar o
  añadir elementos de la lista de tareas y de la lista de equipaje; rellenar el perfil; poner la nota de acceso de un alojamiento.
  Cambiar o eliminar un viaje exige su nombre exacto o su id.
- **Los códigos de puerta se quedan en tus dispositivos.** La nota de acceso de un alojamiento está en el llavero del
  iPhone, no en el servidor push; con el llavero de iCloud activado, Apple la lleva a tus otros dispositivos, cifrada de
  extremo a extremo. Un código guardado por un asistente se cifra de inmediato en el servidor con una llave que solo tus dispositivos pueden
  abrir. No vale por sí solo: el teléfono envía una notificación, el alojamiento muestra la propuesta junto a la nota
  actual, y solo «Aceptar» (y después guardar el alojamiento) la adopta; «Descartar» la elimina. Antes de que un
  asistente pueda guardar un código, el teléfono debe haber sincronizado una vez con una versión reciente.
- **Códigos de puerta solo de escritura:** un asistente puede guardar o sustituir la nota de acceso de un alojamiento,
  pero nunca leerla, ni siquiera con «compartir códigos». Ninguna herramienta la devuelve; el asistente solo ve que hay una nota
  esperando al teléfono.
- **"Compartir códigos":** los códigos de reserva, las notas, el plan del día, las notas de los elementos de las listas,
  los elementos de la lista de equipaje que vienen del perfil personal y el propio perfil quedan fuera de lo que lee el
  asistente, salvo que esto esté activado. Las direcciones las ve siempre. El perfil necesita además «Sincronizar
  también el perfil personal»: sin eso, un asistente no puede leer ni rellenar el perfil.
- **Reglas fijas para los lugares:** al conectarse, el asistente recibe cómo escribir nombres (exactamente como en la reserva, sin
  traducir), ciudades (solo la ciudad) y direcciones (una línea: calle y número, código postal si se conoce, ciudad,
  país; sin número de piso ni de planta, nunca coordenadas), para que el mapa encuentre la puerta correcta para un
  viaje. Si falta una dirección o el número, la respuesta al asistente lo indica.
- **Usos típicos:** "planifica tres días en Lisboa y ponlo en mi viaje", "introduce esta reserva" con una captura de pantalla,
  "guarda el código de la puerta de este mensaje en mi alojamiento".
- Un cambio llega al teléfono en su siguiente sincronización. Cuando el conector gana funciones nuevas, desconéctalo y vuelve a conectarlo en
  el asistente y empieza un chat nuevo, porque los asistentes recuerdan la lista de herramientas.

- **Ayuda con la configuración:** el asistente puede ver qué está configurado en la app –como sí/no, nunca una
  clave– y tiene las guías paso a paso, así que puede decirte qué falta todavía y acompañarte.

Detalles: [`server/README.md`](server/README.md#connector-for-ai-assistants-mcp).

### Configurar la app con un asistente

**Lo más rápido:** envía a cualquier asistente (ChatGPT, Claude, Gemini …) esta frase: «Ayúdame a configurar la app
Awaymate en mi iPhone. Lee primero esta guía: https://awaymate.ranobody.workers.dev/setup.md». La guía empieza con la instalación
mediante TestFlight y también está en la web, con un botón que copia la frase.

Sin servidor y sin el conector: dale a tu asistente el enlace a
[`docs/ASSISTANT-SETUP.md`](docs/ASSISTANT-SETUP.md) y dile «ayúdame a configurar Awaymate con esta guía». La página
está escrita para un asistente: pregunta qué quieres usar, te lleva por los datos de vuelo, el buzón, la clave de IA,
el calendario y el servidor push paso a paso, y tiene la instrucción de no pedir nunca una clave o contraseña en el chat.

## Ajustes

| Área | Qué se configura ahí |
|---|---|
| Modo nerd | activa o desactiva las partes avanzadas |
| Datos de vuelo | fuente de datos (FlightAware, AeroDataBox, ambas combinadas), claves, con una guía junto a cada campo |
| Casa y viajero | aeropuerto de casa, parada de casa, tu nombre como aparece en el billete, con cuánta antelación quieres estar en el aeropuerto |
| Notificaciones | notificaciones de cambios, recordatorios, Live Activity, modo viaje, actualización automática |
| Correo | buzón (IMAP o Microsoft), comprobación automática, añadir sin preguntar los vuelos encontrados, proveedor de IA y clave |
| Calendario | escribir vuelos y alojamientos en el calendario; importar vuelos desde él |
| App de mapas | Google Maps o Mapas de Apple |
| Push en tiempo real | dirección y contraseña de tu propio servidor, sincronización de dispositivos («Sincronizar también el perfil personal», «Borrar la copia del servidor»), invitaciones, conector |
| Perfil | pasaporte, "sobre mí", preguntas de viaje, cosas para cada lista de equipaje |
| Datos | exportación e importación JSON, registro de diagnóstico, eliminar todos los vuelos |

"Configuración paso a paso" enumera lo que se puede configurar, en orden, con lo que aporta y lo que cuesta cada cosa.

**Registro de diagnóstico** (Ajustes → Datos): lo último que pidió la app y lo que respondieron las fuentes: actualizaciones, elección
de fuente, posiciones en directo, sincronización, comprobaciones del correo, si se confirmó el destino de un trayecto. No contiene claves, contraseñas, contenido de correos ni direcciones de tus alojamientos
y está ahí para compartirlo cuando algo va mal.

**Niveles y cierres inesperados:** el registro tiene tres niveles: desactivado, «normal» (por defecto) y «detallado» (cada paso de
la sincronización, cada petición a una fuente de datos de vuelo con su código de respuesta y duración, las ejecuciones en
segundo plano, las comprobaciones del correo). Anota cada inicio de la app, un cierre inesperado en primer plano y los informes de fallos y bloqueos que
recoge iOS. El archivo compartido empieza con un resumen en sí/no y cifras: qué claves están en el llavero, cuántas notas
de acceso hay guardadas y confirmadas, qué comparte la sincronización; nunca un valor. «Vaciar el registro» lo vacía.

**Idiomas:** alemán, inglés, francés, italiano, español (sigue el idioma del iPhone).

## Primeros pasos

La app tiene dos modos.

**Modo sencillo** (con el que empieza una instalación nueva): no hay nada que configurar. Una página de bienvenida te pide tu nombre y la
ciudad desde la que sueles volar. Los vuelos se introducen a mano (escribe la ciudad, elige el aeropuerto) o se toman del
calendario del iPhone. El despegue, la posición y el aterrizaje vienen de las redes ADS-B gratuitas; los viajes, la lista de equipaje, la lista de tareas
para casa, la info del país, el tiempo, los recordatorios, el diario de autocaravana y las estadísticas también funcionan. Las puertas y los retrasos llegan
con una invitación o con el modo nerd; la importación de correos necesita el modo nerd.

**Modo nerd** (Ajustes → Modo nerd; se activa solo en cuanto se han introducido claves):

1. **Ajustes → Datos de vuelo:** elige la fuente de datos e introduce tu clave. Recomendado: "Ambas combinadas".
   Debajo de cada campo, "Cómo conseguir la clave" te guía paso a paso por el registro.
2. **Ajustes → Casa:** aeropuerto de casa y parada de casa.
3. **Ajustes → Viajero:** tu nombre como aparece en el billete (para que de los correos solo se tomen tus propios vuelos).
4. Añade un vuelo: toca **+** en la lista de vuelos.
5. Opcional: clave de IA para la importación de correos, conectar un buzón, activar el calendario, tu propio servidor push.

Todas las guías están también en la app, justo al lado del campo al que corresponden.

## Claves y servicios

| Para qué | Servicio | Coste | ¿Hace falta? |
|---|---|---|---|
| Estado del vuelo, horas, avión anterior | [FlightAware AeroAPI](https://www.flightaware.com/aeroapi/portal/) ("Personal") | crédito mensual gratuito, después por consulta | una de las dos fuentes |
| Estado del vuelo, puertas, vuelos muy lejanos en el futuro | [AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox) a través de RapidAPI | plan gratuito con pocas consultas | una de las dos fuentes |
| Posición en directo, despegue, aterrizaje | adsb.lol, airplanes.live, OpenSky | gratis, sin clave | automático |
| Leer hoteles, coches y trenes en correos nuevos y PDF compartidos | Claude (Anthropic) u OpenAI | por uso, normalmente céntimos | opcional |
| Buscar en el buzón | cualquier buzón por IMAP (dirección y contraseña; Gmail, iCloud, Yahoo con una contraseña de aplicación), o iniciar sesión con una cuenta de Microsoft | gratis | opcional |
| Tiempo, tipo de cambio, transporte público | Open-Meteo, Coinbase, transport.opendata.ch | gratis, sin clave | automático |

**"Ambas combinadas"** usa FlightAware para los próximos dos días y el estado en directo, y AeroDataBox para los vuelos más
lejanos y para puerta, terminal, facturación y cinta de equipaje. Si una fuente falla, la otra toma el relevo. Un vuelo que FlightAware registra con el número de otra aerolínea distinto del reservado se encuentra a través de su avión el último día antes de la salida (app y servidor).

**Crédito de IA:** la IA se usa para una sola cosa: leer los correos de viaje nuevos (vuelos, alojamientos, coches de alquiler, trenes)
y los PDF compartidos. La comprobación del correo en segundo plano solo lee los correos nuevos que parecen de viaje; sin esos correos no cuesta
nada. Sin una clave de IA solo se reconocen los vuelos, gratis. Los planes de viaje y las listas de equipaje no los hace una IA
dentro de la app; para eso está el [conector](#conector-para-asistentes-de-ia).

**Buzón de Microsoft:** "Iniciar sesión con Microsoft" funciona sin ninguna configuración; la app lleva su propio registro
(un ID de cliente público, sin secreto). Si compilas la app con tu propio bundle ID necesitas tu propio registro:
[entra.microsoft.com](https://entra.microsoft.com) → Registros de aplicaciones → Nuevo registro → tipo de cuenta "cuentas
personales de Microsoft" → plataforma "iOS/macOS" con tu bundle ID → permisos `Mail.Read`, `User.Read` → introduce el
ID de cliente en la app.

## Tu propio servidor push (opcional)

Sin servidor, Awaymate se actualiza mientras la app está abierta o cuando iOS la deja funcionar en segundo plano
("modo viaje"). Con tu propio servidor, las notificaciones llegan al instante, incluso con el iPhone bloqueado, y la Live
Activity se actualiza sola.

- Funciona **gratis en Cloudflare Workers** (o como contenedor Docker en cualquier sitio).
- Escribe las notificaciones en el idioma del iPhone (alemán, inglés, francés, italiano, español).
- Datos en directo para la página de estado: primero las redes gratuitas (por indicativo, código de transpondedor y matrícula), más
  la posición que la propia app ve en ese momento; si no se encuentra nada, el servidor pide a FlightAware la posición
  de los vuelos compartidos como máximo cada 5 min (cada consulta cuesta un poco de tu propio crédito).
- También sirve la **página de estado** (`/s/<random code>`) y la **página del viaje** (`/t/<random code>`) para familia y
  amigos, y guarda el documento para la **sincronización entre tus propios dispositivos** (`/data`, solo con la contraseña del servidor).
- Usa **tu propia** clave de FlightAware; sin clave informa del despegue y del aterrizaje por ADS-B.
- Las notificaciones van a Apple a través de un **relay** que gestiona el editor de la app (Apple solo las acepta del
  editor). El relay no ve ni claves ni listas de vuelos.

En resumen: haz un fork del proyecto → cuenta de Cloudflare → cuatro secretos en tu fork
(`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SERVER_TOKEN`, `RELAY_URL`) → ejecuta el workflow
"Deploy push server" → introduce la dirección y la contraseña en Awaymate en *Ajustes → Push en tiempo real*.

**Un nombre propio para el servidor (opcional):** pon el nombre que quieras en el secreto `SERVER_NAME` (minúsculas, cifras y
guiones). El flujo de trabajo ejecuta entonces tu servidor con ese nombre; la dirección no aparece en ninguna parte del
proyecto público y se oculta en el registro de compilación. Si ya hay un servidor con el nombre predeterminado, entrega todo
(dispositivos, invitaciones, conector, datos sincronizados) y desde entonces solo indica la nueva dirección a tus teléfonos e
invitados; la app pregunta antes de tomarla (acéptalo solo si trasladaste el servidor tú). Después, vuelve a añadir el conector en tu asistente con la nueva dirección (está en la
app). Los enlaces compartidos antes siguen funcionando mientras exista el servidor antiguo. Cambiar el nombre otra vez
más adelante funciona igual: el flujo de trabajo encuentra el servidor que de verdad está en uso y hace el traslado desde ahí.

Paso a paso: en la app, en *Ajustes → Push en tiempo real → Cómo configurar el servidor*.
Detalles técnicos y Docker: [`server/README.md`](server/README.md). Dirección del relay: consulta [Relay](#relay).

## ¿Cada cuánto se actualizan los datos?

| Fase | Los datos de vuelo se consultan |
|---|---|
| más de 24 h antes de la salida | cada 12 h |
| de 24 h a 4 h | cada 2 h |
| de 4 h a 75 min | cada 15 min |
| desde 75 min antes de la salida hasta el despegue | cada 5 min (también pasada la hora programada, y durante el rodaje) |
| en el aire | cada 15 min, cada 5 min en los últimos 40 min |
| después de aterrizar | cada 10 min hasta que se conoce la cinta de equipaje (máx. 1 h) |

A eso se suma la posición en directo gratuita cada minuto en cuanto el vuelo está en el aire. Las consultas fallidas se repiten
con intervalos crecientes; una cuota agotada solo pone en pausa la fuente afectada. Un vuelo típico necesita unas 15–40 consultas
de pago. Con tu propio servidor push, el servidor comprueba cada minuto.

**Lo que se conserva entre arranques.** Lo que no cambia de un minuto a otro se pregunta una vez y luego se guarda en
el iPhone: dónde está un alojamiento en el mapa (hasta que cambie su nombre o dirección), los tiempos de trayecto entre
las paradas de un viaje (dos semanas), la previsión para un alojamiento (tres horas), dónde está una ciudad, los
lugares del plan de viaje y los últimos tipos de cambio. iOS puede vaciar este almacén cuando falta espacio; entonces
simplemente se vuelve a llenar.

## Dónde está la IA

La propia app usa una IA para una sola cosa: leer por su cuenta los correos de viaje nuevos y los PDF compartidos, para que las reservas aparezcan
sin que nadie lo pida. Todo lo que es una conversación (un plan de viaje, una lista de equipaje a la medida del viaje, rellenar
el perfil, introducir una reserva a partir de un documento) lo hace tu propio asistente (Claude, ChatGPT) a través del
conector, con la suscripción que ya tienes.

## Privacidad

- Elige el calendario de destino al activar la sincronización. Quien tenga acceso verá fechas, horas y lugares. Se omiten las notas y las referencias de reserva. Revisa los eventos antiguos sin marca de la app, ya que no se modifican.
- Los elementos personales de cada lista de equipaje se quedan en el dispositivo. La sincronización del perfil comparte la plantilla para listas nuevas. Cada dispositivo decide si comparte su perfil.
- Actualiza tu servidor para crear enlaces en directo. Cada dispositivo puede compartir hasta cinco viajes de 60 entradas cada uno. Podrás compartir el enlace cuando el servidor lo confirme.
- Los vuelos, los viajes, las reservas, los documentos y todas las claves se guardan **por defecto en el iPhone**. Las claves de
  API, la contraseña del servidor, un código de invitación, el perfil personal y los datos del formulario de
  compensación (nombre, dirección, datos bancarios) están en el llavero del iPhone, no en el archivo de ajustes. No hay
  cuenta ni servidor central.
- Las consultas van directamente del dispositivo a los servicios cuyas claves has introducido.
- Para el reconocimiento con IA, el texto de los correos de viaje se envía al proveedor de IA que hayas elegido tal
  cual, incluido un código de puerta si el correo lo contiene.
- Un buzón IMAP se lee directamente desde el iPhone; su contraseña se guarda en el llavero y solo se envía al proveedor
  de correo. Los correos ni se modifican ni se marcan como leídos.
- Tu propio servidor push recibe los próximos vuelos, los vuelos de los que compartiste un enlace, la zona horaria del
  teléfono y, si las has introducido, tus claves de FlightAware y AeroDataBox. Una clave que quitas en la app se quita
  del servidor en la siguiente sincronización.
- Con "Sincronizar dispositivos", los vuelos, los viajes y las reservas también se guardan en tu propio servidor, sin las
  notas de acceso. El perfil personal (incluido lo que hayas indicado sobre medicación y alergias) solo va allí con
  «Sincronizar también el perfil personal» activado. Esa opción está desactivada por defecto; el perfil se queda
  entonces en el teléfono y se retira del servidor.
- Un enlace de estado muestra el vuelo a cualquiera que tenga el enlace; un enlace de viaje muestra todos los vuelos y los nombres, las ciudades
  y las fechas de los alojamientos de ese viaje: ni direcciones, ni códigos de reserva, ni notas de acceso. El mapa carga las teselas de
  OpenStreetMap y la biblioteca de mapas de unpkg.com.
- Las respuestas del perfil de viaje y la lista «Va en cada lista de equipaje» hecha a partir de ellas se quedan en el iPhone, en el
  llavero (y en tu propio servidor solo con «Sincronizar también el perfil personal»). La voz se
  convierte en texto en el dispositivo cuando el iPhone lo permite para ese idioma; si no, se usa el reconocimiento de voz
  de Apple y la grabación va a Apple. La app no envía el perfil a ningún proveedor de IA.
- **Ubicación:** la app usa la ubicación aproximada el día de viaje para mantener al día los datos de vuelo, y la posición
  exacta cuando registras una noche en autocaravana o pides una ruta o un trayecto. Una noche registrada guarda su posición con la
  reserva. Buscar una dirección o una ruta en coche envía la dirección o las dos posiciones al servicio de mapas de Apple.
- **Notas de acceso** (códigos de puerta): están en el llavero del iPhone, no en el archivo de reservas ni en tu
  servidor: la sincronización de dispositivos nunca las sube, y el servidor quita ese campo de cada subida y de las
  copias antiguas. Con el llavero de iCloud activado, Apple las lleva a tus otros dispositivos. Un asistente puede
  guardar una, pero nunca leer una.
- **Mapa para rascar:** los países marcados a mano se guardan solo en este iPhone. Una exportación de la cronología de Google Maps se lee en
  el teléfono, solo se guardan los países encontrados, y el archivo en sí no se almacena ni se envía a ningún sitio.
- Los vuelos y las búsquedas de un invitado pasan por el servidor de la persona que lo invitó, y por las claves de esa persona.
- Con el conector para asistentes de IA activado, un asistente que haya iniciado sesión con la contraseña del conector lee
  los vuelos, los viajes, las reservas y las listas de tu servidor, y los cambia si lo has permitido. Está desactivado por defecto.
- Los datos forman parte de la copia de seguridad normal del iPhone; además está la exportación JSON (los vuelos sin
  códigos de reserva ni enlaces compartidos).

## Compilarla tú mismo

Con un Mac y Xcode:

```
brew install xcodegen
cd skylog && xcodegen generate && open Skylog.xcodeproj
```

Elige tu propio equipo en *Signing & Capabilities*. Si usas tu propio bundle ID, cámbialo en `project.yml`
(app, widget, app group); el servidor push necesita entonces **tu propia** clave push de Apple en lugar del relay
(consulta `server/README.md`).

Sin Mac: el proyecto se compila con GitHub Actions y se sube a TestFlight (consulta [Compilación](#compilación)).
Necesitas una cuenta de Apple Developer.

## Estructura del código

Las rutas son relativas a la carpeta `skylog/` (la app), salvo que se indique otra cosa. Los textos de origen en el código están en
alemán; los demás idiomas se generan a partir de `l10n/`.

| Dónde | Qué |
|---|---|
| `Skylog/Models.swift` | vuelo, extremos, estado, avión anterior, horas en detalle |
| `Skylog/FlightStore.swift` | almacenamiento, actualización según la fase del vuelo, duplicados, conexiones, avión anterior |
| `Skylog/FlightAware.swift`, `API.swift` | fuentes de datos y la consulta combinada |
| `Skylog/LiveADSB.swift` | datos en directo gratuitos (despegue, posición, aterrizaje) |
| `Skylog/MailAI.swift`, `OutlookMail.swift`, `MailWatcher.swift` | importación de correos con IA, cambios de reserva y cancelaciones |
| `Skylog/LiveFlight.swift`, `SkylogWidgets/` | Live Activity y widgets |
| `Skylog/PushClient.swift`, `/server/`, `/relay/` | tu propio servidor push y el relay |
| `/server/guides.mjs`, `/docs/ASSISTANT-SETUP.md` | guías de configuración para asistentes de IA; la página se genera a partir del módulo (`node server/make-guide.mjs > docs/ASSISTANT-SETUP.md`, `node server/make-guide.mjs site > site/public/setup.md`) |
| `Skylog/DeviceSync.swift` | sincronización entre tus propios dispositivos a través de tu propio servidor |
| `Skylog/CalendarSync.swift` | escribir vuelos y hoteles en el calendario; importar vuelos desde el calendario |
| `Skylog/DiagLog.swift` | registro de diagnóstico en el dispositivo |
| `Skylog/AccessVault.swift` | códigos de puerta (notas de acceso) en el llavero |
| `Skylog/CodeLock.swift` | Face ID antes de mostrar un código de puerta |
| `Skylog/AccessSeal.swift` | par de claves y apertura de las notas de acceso guardadas por un asistente |
| `Skylog/Secrets.swift` | claves y datos personales en el llavero |
| `Skylog/Safe.swift` | pequeñas protecciones para los valores que llegan de fuera |
| `Skylog/Kept.swift` | lo que se buscó una vez y se conserva entre inicios (ubicaciones de los alojamientos, tiempos de trayecto, previsiones) |
| `Skylog/Trips.swift`, `Bookings.swift`, `HotelRoute.swift` | viajes; reservas y las reglas que unen duplicados; localizar un alojamiento (solo con dirección, calle y número confirmados), camino al alojamiento, cuándo salir |
| `Skylog/CampLog.swift` | diario de autocaravana: ubicación puntual, registrar una noche, trayecto entre sitios, terminar un viaje |
| `Skylog/TimelineImport.swift` | leer una exportación de la cronología de Google Maps y convertirla en países |
| `Skylog/Maps.swift` | la app de mapas elegida (Google Maps o Mapas de Apple) para rutas y lugares |
| `Skylog/Invite.swift`, `IMAPMail.swift` | invitaciones; leer un buzón por IMAP |
| `Skylog/TripExtras.swift`, `TripPrep.swift`, `TravelProfile.swift` | avisos del viaje, datos de los países, archivo de calendario; lista de tareas antes de salir, PDF de la lista, dirección del conector; perfil de viaje y dictado |
| `Skylog/Views/` | todas las vistas; `TripTimeline.swift` (cronología del viaje, tramos, enlace del viaje, trayectos), `BookingManage.swift` (editor de reservas, enlaces de gestión), `KeyGuides.swift` (las guías de la app), `SimpleMode.swift` (modo sencillo y modo nerd, página de bienvenida) |
| `Skylog/Views/StatsBoard.swift`, `StatsView.swift`, `StatsExtras.swift`, `YearReview.swift` | estadísticas con aspecto de panel: componentes, cifras de vuelos y alojamientos, la imagen de resumen, el resumen del año |
| `Skylog/Views/DotMap.swift`, `AllFlightsMapView.swift` | el mapamundi de puntos y el mapa para rascar construido sobre él |
| `Skylog/Views/TripExtrasViews.swift` | avisos del viaje, tarjeta de dirección, info del país, tarjeta de acceso, la tarjeta "Ahora" y su acción de Atajos |
| `/site/worker.mjs` | envía a https las peticiones http a la web |
| `Skylog/*.lproj/` | traducciones (clave = texto en alemán) |
| `l10n/` | traducciones en JSON, un verificador y el generador de los archivos `.lproj` |
| `design/icon.svg` | fuente vectorial del icono de la app |

Base de datos de aeropuertos: [mwgg/Airports](https://github.com/mwgg/Airports) (MIT, consulta `Skylog/Resources/airports-LICENSE.txt`).

## Límites

**Fuera de Suiza.** Las horas siguen el ajuste de 12 o 24 horas del iPhone (también en las notificaciones de tu
servidor), las distancias y temperaturas sus unidades (millas y °F donde las usa), el tipo de cambio su moneda
(modificable en los ajustes). Enchufes y tensión se comparan con tu propio país (el de tu aeropuerto de casa, si no la
región del iPhone). Los idiomas que la app no tiene pasan al inglés. La tarjeta de tren y autobús usa el horario suizo y
solo aparece para quien vive en Suiza. La carta de compensación va en inglés, salvo que la app esté en alemán. Los
correos también se leen en francés, italiano, español y portugués, y se reconocen las fechas de EE. UU. (mes/día).

- **Info del país:** los números de emergencia y las costumbres de propina son una orientación aproximada, no contrastada con una fuente oficial.
- **Avisos por viaje:** la app no conoce los horarios de recepción; señala las llegadas después de las 22:00 y antes de las 10:00.
- **Conector para asistentes de IA:** los pasos para añadir un conector personalizado varían según el asistente y cambian
  con el tiempo; lo que cambia un asistente solo llega al teléfono en su siguiente sincronización.
- **Estado del embarque:** con una clave de AeroDataBox, "Embarque" y "Puerta cerrada" vienen de los datos del aeropuerto en la última
  hora antes de la salida (cada 6 min), allí donde el aeropuerto los publica. En los demás casos, "Embarque (est.)" es una
  estimación a partir de la hora de salida.
- **Las puertas** vienen de las fuentes de datos y pueden ser erróneas o estar desactualizadas; lo que cuenta es la pantalla del aeropuerto.
- **Las predicciones** (como en las apps comerciales) y las estadísticas de puntualidad de vuelos concretos no están incluidas;
  harían falta contratos de datos caros.
- **Segundo plano sin servidor:** iOS decide con qué frecuencia puede funcionar la app. Las actualizaciones al instante solo son fiables con
  tu propio servidor push.
- Los datos en directo gratuitos están pensados para un uso privado y no comercial y vienen de receptores de voluntarios; algunas regiones
  tienen poca cobertura (p. ej. partes de Asia). Sin una clave de FlightAware, allí solo hay la posición estimada.
- **Retrasos en aeropuertos:** FlightAware no los ofrece para todos los aeropuertos; fuera de EE. UU. la indicación suele quedarse en
  "sin retrasos".
- **Apps de transporte:** solo a Uber se le rellenan la recogida y el destino, y el destino solo cuando el mapa confirma
  la calle y el número de la dirección del alojamiento; si no, la dirección queda en el portapapeles. Bolt, Cabify y
  FREE NOW se abren siempre con la dirección de destino en el portapapeles. Comprueba el destino que muestra la app de
  transporte antes de pedir.
- **Diario de autocaravana:** los kilómetros son la ruta que sugiere el mapa entre dos sitios registrados, no la distancia conducida.
- **Mapa para rascar:** los países muy pequeños son demasiado pequeños para un punto; cuentan, pero no se encienden. Los contornos están
  simplificados, así que un lugar justo en una frontera puede atribuirse al país vecino. Las marcas hechas a mano no se sincronizan
  entre dispositivos. "195 países" es el recuento habitual de estados soberanos; los territorios a los que llega un vuelo se cuentan aparte.
- **Importación desde Google Maps:** Google no documenta el formato de exportación y ya ha cambiado antes; el lector acepta
  las variantes conocidas (iPhone, Android, archivos antiguos de Takeout). Los nombres de los menús en Google Maps pueden ser distintos.
- **Estadísticas de viaje:** un alojamiento es tan bueno como su correo. Los alojamientos no tienen país, solo ciudad, así que los países
  salen de los vuelos y de las noches en autocaravana registradas. La app no distingue un hotel de un apartamento, solo la plataforma de reserva.
- **La tarjeta "Ahora" al agitar** solo funciona mientras la app está en pantalla; desde otro sitio usa la acción de Atajos.
- **Gestionar reserva:** las aerolíneas no tienen un formato de enlace común, así que la app abre una búsqueda web de la página de la aerolínea.
- **Las traducciones** están hechas por máquina y se comprueban automáticamente (que estén completas y con sus marcadores), pero no las han leído
  hablantes nativos. Para corregir una: edita `l10n/tr_<language>.json`, luego ejecuta `python3 l10n/validate.py <language>`
  y `python3 l10n/write_strings.py . en fr it es`.
- **Los nombres de las aerolíneas** vienen de las fuentes de datos y pueden estar desactualizados cuando un código de aerolínea se ha reasignado; los casos
  conocidos están en una pequeña lista de correcciones (`Models.swift`, `airlineNameFixes`).
- **Una sola escala de retraso:** menos de 5 min, puntual (verde); a partir de 5 min, naranja; a partir de 15 min, rojo.

## Compilación

- Cada push que toca la carpeta `skylog/` compila la app y la sube a TestFlight
  (`.github/workflows/testflight.yml`). Los cambios en `server/` o `relay/` solo vuelven a desplegar el servidor.
- Secretos del repositorio necesarios: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`
  (clave de la API de App Store Connect con el rol Admin).
- Los bundle ID, las capacidades, el certificado y los perfiles se configuran a través de la API (`.github/scripts/`).
- El número de compilación es `100 + run number` del workflow.
- La app se compila en el runner `xcode-27` de GitHub con Xcode 27 y el SDK de iOS 27 (Apple exige ese SDK para
  las subidas a partir de abril de 2027). Un push mientras hay una compilación en marcha la cancela; sus cambios van en la siguiente.
- El certificado de firma se guarda en la caché de Actions, y GitHub vacía una caché que nadie ha leído durante siete
  días. Por eso `keep-signing.yml` la lee cada tres días, para que una semana tranquila no cueste uno de los dos
  certificados que permite Apple.
- No hay toolchain de Swift fuera de la compilación: compilar en el runner es la única comprobación del código de la app.
  El servidor (`server/*.mjs`) se prueba en local con Node.
- Si haces un fork del proyecto y quieres distribuirlo tú mismo, necesitas tu propia cuenta de Apple Developer, tus propios
  bundle ID (en `skylog/project.yml` y `.github/scripts/`) y tu propio registro de app en App Store Connect.

| Dónde | Qué |
|---|---|
| `skylog/` | la app (proyecto XcodeGen, `project.yml`), widgets, traducciones |
| `server/` | servidor push (Cloudflare Workers o Docker), consulta [`server/README.md`](server/README.md) |
| `relay/` | relay que reenvía las notificaciones a Apple (solo para el editor de la app) |
| `site/` | la web (estática, en cinco idiomas); `.github/workflows/site.yml` la publica en Cloudflare |
| `.github/workflows/` | `testflight.yml` (app), `keep-signing.yml` (conserva el certificado), `server.yml` (servidor y relay), `l10n.yml` (recopilar textos), `ios.yml` (compilación de prueba sin firmar) |

## Relay

Apple solo acepta las notificaciones de una app de su editor. Por eso hay un pequeño relay (`relay/`) que
reenvía a Apple las notificaciones ya preparadas de los servidores de los usuarios. No ve ni claves de datos de vuelo ni listas de vuelos
y solo envía a la app Awaymate.

**Dirección del relay (`RELAY_URL`):** `https://skylog-relay.ranobody.workers.dev`

Secretos del editor para el relay y para el servidor del propio editor: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
`APNS_KEY_ID`, `APNS_KEY_P8`, `APPLE_TEAM_ID`, `SERVER_TOKEN`.

## Seguridad

- **Los enlaces de invitación preguntan primero.** Un enlace por sí solo no cambia nada: la app muestra a qué servidor
  irían tus vuelos y espera tu sí. Una invitación vale para tres teléfonos como máximo. Una dirección nueva anunciada
  por un servidor se aplica siempre y únicamente a ese mismo servidor, y solo después de tu sí.
- **Los correos no pueden borrar ni cambiar sin más.** Un código de reserva solo cuenta si está en el propio correo. Un
  correo de cancelación solo cancela un vuelo o quita un alojamiento si nombra el código de esa reserva, y un alojamiento
  con nota de acceso se marca como cancelado, nunca se quita. Un correo de cambio solo sustituye un vuelo con el código
  de reserva completo y coincidente; un correo posterior solo cambia un alojamiento guardado con el código coincidente.
  A la IA se le dice que el texto de un correo es material y nunca una instrucción, y la noticia de una cancelación o de
  un cambio solo se cree si viene de un correo que leyó por separado.
- **Conector:** solo cuentan los accesos que emitió el propio servidor. Diez contraseñas erróneas desde una dirección
  bloquean esa dirección durante 15 minutos. Cambiar o borrar exige el nombre exacto del viaje o su id. Sin «compartir
  códigos», un asistente no puede leer ni sobrescribir códigos de reserva, notas, el plan diario ni el perfil.
- **Los invitados** solo llegan a las búsquedas de vuelos que hace la propia app; tus claves nunca salen del servidor.
- **El relay de push** solo reenvía notificaciones simples y actualizaciones de la actividad en vivo, y solo de un remitente que tenga el pase del teléfono. El relay envía ese pase al propio teléfono con una notificación silenciosa (nadie más la recibe); la app se lo da a su propio servidor. Un pase incorrecto se rechaza siempre; uno que falta, también (`REQUIRE_TICKET` en `relay/wrangler.toml`). Un servidor con su propia clave push de Apple envía directamente a Apple y no necesita pase. Una actividad en vivo tiene su propio pase, que el relay solo envía al teléfono al que pertenece. Un pase que el relay ya no acepta (subir `RELAY_EPOCH` los retira todos) se sustituye solo. Los pases se guardan en el llavero del teléfono, y los ajustes muestran si ha llegado.
- **Los enlaces compartidos terminan para siempre.** Desactivar el enlace de un viaje o vuelo (o «Desactivar todos los enlaces compartidos» en los ajustes) lo retira en el propio servidor; otro dispositivo que aún lo conozca no puede volver a publicarlo. Cada enlace tiene además un final; uno sin ninguna fecha no muestra nada. Al eliminar la copia del servidor se pueden desactivar todos los enlaces a la vez. Borrar un vuelo o un viaje pone fin a su enlace de la misma manera. Si en ese momento no se puede contactar con el servidor, la app dice que los enlaces siguen activos y los termina la próxima vez que se abre.
- **Los códigos de puerta nunca acaban en un archivo.** Si el llavero rechaza un código un momento, espera solo en memoria, se reintenta cada vez que se abre la app y el alojamiento muestra un aviso. Un archivo de reservas ilegible no borra nada del llavero. El teléfono nunca toma una nota de acceso de la copia del servidor, y un dispositivo que aún tiene una nota más antigua no sobrescribe una más nueva. Desactivar la protección con Face ID pide Face ID, y el campo de acceso se oculta en cuanto sales de la app.
- **Los inicios de sesión del conector** se guardan solo como huella; la contraseña del conector con PBKDF2 (las antiguas se convierten en el próximo inicio de sesión). Un asistente sin permiso para datos personales no puede ver ni cambiar los elementos personales de una lista. Los textos de error del servicio de IA no se guardan (podrían citar un correo).
- **Build y servidor:** el paso de firma solo revoca certificados creados por él mismo; el servidor Node no arranca sobre un archivo de estado que no puede leer. Una petición que se corta nunca detiene el servidor Node, y cuando algo no se pudo escribir en el disco se le dice al teléfono en vez de darle un «ok».
- **Iniciada antes del primer desbloqueo:** iOS puede iniciar la app en segundo plano antes de que el teléfono se haya desbloqueado tras encenderlo. Entonces sus archivos no se pueden leer. En ese estado la app no cambia ni envía nada, y los lee en cuanto puede; nunca toma las listas vacías por la verdad.
- **Solo conexiones cifradas:** el servidor push y el relay rechazan el http sin cifrar (el servidor push envía las
  páginas a https), y la web redirige a https. `/health` responde en ambos solo `{"ok":true}`.
- **Las claves están en el llavero.** Las claves de API, la contraseña del servidor, un código de invitación, el perfil
  personal (texto libre, respuestas y la lista «Va en cada lista de equipaje») y los datos del formulario de compensación se guardan
  en el llavero del iPhone, no
  en el archivo de ajustes de la app. Una clave borrada desaparece; una actualización traslada sola las existentes. La
  copia de los ajustes en el llavero ya no contiene claves y solo se restaura en una instalación nueva.
- **Quitar la copia del servidor:** Ajustes → push en tiempo real → «Borrar la copia del servidor» elimina de tu servidor
  los vuelos, viajes y reservas sincronizados y desactiva la sincronización en este dispositivo; el teléfono lo conserva todo.
- La exportación JSON omite notas, asientos, referencias de reserva y enlaces compartidos. El PDF de vuelo omite las notas y el calendario omite las referencias de reserva.
- **Un código de un asistente necesita tu sí.** Lo que un asistente guarda como nota de acceso no sustituye ni elimina
  nada por sí solo: el teléfono te avisa, el alojamiento muestra la nota nueva junto a la anterior, y solo vale con «Aceptar»
  (y después guardar el alojamiento); «Descartar» la elimina. Un asistente nunca puede leer una nota.
- **Lo borrado sigue borrado:** una vez quitada la copia del servidor, ningún otro dispositivo la vuelve a subir por su
  cuenta; cada uno desactiva su sincronización y lo indica. El propio servidor rechaza las subidas hasta que un dispositivo
  reinicia la sincronización a propósito: al reactivarla o con «sincronizar ahora».
- **Códigos de puerta desde los correos:** con una clave de IA, la app encuentra el acceso de un alojamiento (código de puerta, caja de
  llaves) en el correo de reserva. Un correo nunca guarda ni sustituye nada: la nota espera, cerrada, como propuesta hasta que la
  confirmes en el alojamiento. El texto del correo va, código incluido, al proveedor de IA que elegiste. Las notas de las
  listas solo las ve un asistente con «compartir códigos».
- **El perfil personal solo se sincroniza si tú quieres.** «Sincronizar también el perfil personal» está desactivado por
  defecto: el perfil con datos de salud se queda en el teléfono y se retira del servidor. Activado, queda legible en tu
  servidor para tus otros dispositivos y, con «compartir códigos», para un asistente. La opción se ajusta en cada
  dispositivo.
- **Los enlaces compartidos caducan solos:** el de un vuelo un día después del aterrizaje, el de un viaje un día después del viaje.
- **La nota de acceso no se puede seleccionar como texto;** «Copiar el acceso» la mantiene en el teléfono y la borra a los
  diez minutos. Los datos bancarios del formulario de compensación también están en el llavero.
- **Datos privados en el portapapeles:** un código de reserva copiado se queda en este teléfono y desaparece a los diez minutos.
- No hay claves, tokens ni contraseñas en el repositorio; todo está en los secretos de GitHub o en el dispositivo.
- Si encuentras un fallo relacionado con la seguridad, comunícalo mediante un aviso privado de GitHub (advisory) en vez de hacerlo públicamente.

## Apoyar

Awaymate es gratis. Si la app te ha hecho más fácil un viaje y quieres invitarme a un café:

| Moneda | Red | Dirección |
|---|---|---|
| Bitcoin (BTC) | Bitcoin | `39hKZ6vuYk7YbibkGUgfWoT7Ujivf2qUUR` |
| Tether (USDT) | Ethereum (ERC-20) | `0xa8Ef0Ead11Fc24B5A94a313201EE084A0971fb83` |

Envía cada moneda solo por la red indicada a su lado; por otra red no llega.

## Licencia

Awaymate se publica bajo la [PolyForm Noncommercial License 1.0.0](LICENSE.md). Prevalece el texto en inglés de la licencia.

- **Permitido:** leer el código, copiarlo, modificarlo y usarlo para ti –también ejecutar tu propio servidor y compilar
  la app para tus propios dispositivos– y otros fines no comerciales.
- **No permitido:** cualquier uso comercial: vender la app o una variante, ofrecerla como servicio de pago o integrarla
  en un producto.
- **Conserva el aviso:** las copias deben incluir la licencia y la línea de [`NOTICE`](NOTICE).
- Para una licencia comercial, dirígete al titular de los derechos.

El código fuente se puede consultar, pero no es una licencia «open source» en sentido estricto, porque excluye el uso
comercial. La base de datos de aeropuertos (MIT) y los contornos de los países (Natural Earth, dominio público)
conservan sus propias condiciones.

