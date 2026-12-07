# Tema 3 — Cómo lo construimos (herramientas y Docker)

**Presenta: Sergio**
**Duración sugerida: 4-5 minutos. Vas DESPUÉS de Joffer.**

> Tu papel: explicar CON QUÉ hicimos el proyecto (las herramientas) y CÓMO se
> ejecuta sin complicaciones (Docker). Es la parte más "de ingeniería", pero se
> puede contar fácil si lo presentas como "las piezas que usamos y cómo encajan".

---

## Enlace con lo anterior (cómo empezar)

"Joffer nos planteó la pregunta: ¿cuándo conviene la GPU? Para responderla
tuvimos que construir un programa que lance dardos en la CPU y en la GPU y les
tome el tiempo. Les cuento con qué lo hicimos y cómo logramos que funcione en
cualquier computador."

---

## Lo que tienes que lograr que entiendan

1. Las herramientas principales y para qué sirve cada una.
2. Cómo medimos el tiempo de forma justa.
3. Qué es Docker y por qué fue clave para la entrega.

---

## 1. Las herramientas (preséntalas como un equipo)

No tienes que ser técnico; basta con decir qué hace cada una. Puedes apoyarte en
esta lista:

**Qué decir:**

"Usamos varias herramientas, cada una con un papel:

- **C++**: el lenguaje de programación en el que está escrito todo. Es rápido y
  muy usado en cálculo científico.
- **CUDA**: es lo que nos permite escribir programas que corren **dentro de la
  tarjeta gráfica**. Es una tecnología de la empresa NVIDIA. Sin CUDA no
  podríamos darle órdenes a la GPU.
- **cuRAND**: una librería que **genera los números al azar dentro de la GPU**,
  muy rápido. Es nuestra 'máquina de lanzar dardos' en la tarjeta gráfica.
- **cuBLAS**: otra librería de NVIDIA, para operaciones matemáticas. La usamos
  para probar una forma alternativa de **sumar** los resultados.
- **`<random>`**: la 'máquina de lanzar dardos' estándar de C++, pero para la
  CPU. Así comparamos lo mismo en los dos lados.

Todo esto corre sobre una tarjeta **NVIDIA GTX 1650**, que fue donde hicimos las
pruebas de verdad."

**Tip:** si te preguntan "¿qué es una librería?", responde: "código ya hecho por
otros que reutilizamos, para no reinventar la rueda".

---

## 2. Cómo medimos el tiempo (de forma justa)

**Qué decir:**

"Para que la comparación fuera justa, medimos el tiempo de la GPU separándolo en
tres partes:

1. **Preparar** (organizar a los 'cocineros').
2. **Calcular** (lanzar los dardos y sumar).
3. **Traer el resultado** de vuelta de la tarjeta al computador.

Sumamos esas tres partes y eso lo comparamos contra el tiempo de la CPU. Es
importante incluir las tres, porque ese 'preparar' y 'traer' es justo el costo
de organización del que habló Joffer."

**No te compliques:** no hace falta mencionar `cudaEvent_t` ni detalles. Con
"medimos preparar + calcular + traer" es suficiente para el público.

---

## 3. Docker: la parte que pidió el profesor

Esta es la parte más importante de tu tema. Explícala bien.

**Qué decir:**

"El profesor pidió que entregáramos el proyecto de forma que se pudiera abrir y
probar **sin instalar nada a mano**. Para eso usamos **Docker**.

Docker es como una **caja sellada** que empaqueta el programa junto con **todo lo
que necesita** para funcionar: el compilador, las librerías, las versiones
correctas de todo. En vez de decirle a alguien 'instala esto, luego esto otro,
ojo con la versión...', le entregamos la caja y ya.

Así evitamos el clásico problema de **'en mi computador sí funcionaba'**. Con un
solo comando, la caja se arma y el programa corre igual en cualquier máquina que
tenga una tarjeta NVIDIA."

**Analogía:** "Es como llevar un platillo ya preparado con su propio hornito
portátil, en vez de darle a alguien la receta y rezar para que tenga los
ingredientes."

**Si quieres mostrar lo simple que es**, puedes mencionar que se ejecuta con algo
tan corto como:

> `docker run --gpus all mc-gpu`

"...y eso solo ya hace todo: compila, lanza los dardos en CPU y GPU, y genera las
gráficas de resultados."

---

## 4. Cómo está organizado el programa (opcional, si da el tiempo)

"El programa está dividido en partes ordenadas: una para la CPU, una para la GPU,
una para las funciones que probamos, otra para generar las gráficas, y la 'caja'
de Docker. También dejamos pruebas automáticas que verifican que el código no
tenga errores cada vez que lo cambiamos."

(Si vas corto de tiempo, puedes saltarte esta sección.)

---

## Cierre de tu parte (el "pase" al siguiente)

"Entonces ya tenemos el programa construido con estas herramientas, midiendo el
tiempo de forma justa y empaquetado en Docker para que funcione en cualquier
lado. Ahora Isabella nos cuenta qué descubrimos: los resultados."

---

## Posibles preguntas del público (y respuesta corta)

- **"¿Docker es una máquina virtual?"** → Se parece, pero es más liviano. Lo
  importante es que empaqueta el programa con todo lo que necesita.
- **"¿Por qué NVIDIA y no otra marca?"** → Porque CUDA, la tecnología para
  programar la GPU, es de NVIDIA y es la más usada en cálculo científico.
- **"¿Se necesita sí o sí una GPU para probarlo?"** → Para la parte de GPU, sí.
  Pero dejamos un modo que corre solo la parte de CPU en computadores sin tarjeta
  NVIDIA, como respaldo.
- **"¿Qué es compilar?"** → Traducir el código que escribimos a algo que la
  máquina pueda ejecutar. Docker se encarga de eso solo.

---

## Tu resumen en una frase

"Lo construimos en C++ con CUDA/cuRAND para la GPU y lo empaquetamos en Docker,
una 'caja' que hace que funcione en cualquier computador con un solo comando."
