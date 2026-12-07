# Guía explicativa del proyecto — explicado desde cero

> Este documento explica, en lenguaje sencillo y sin dar nada por sabido, qué
> hace nuestro proyecto y por qué. Está pensado para que cualquiera del grupo
> pueda entenderlo y explicarlo, aunque sea la primera vez que oye hablar de
> GPU, CUDA o Monte Carlo.

---

## 1. La idea en una frase

Queremos **calcular el área (o el volumen) bajo una curva usando el azar**, y
comparar cuánto tarda en hacerlo **el procesador normal del computador (CPU)**
frente a **la tarjeta gráfica (GPU)**. La pregunta central es:

> ¿A partir de cuántos "dardos lanzados al azar" conviene usar la tarjeta
> gráfica en lugar del procesador normal?

Esa es toda la historia. El resto del documento explica cada pieza de esa frase.

---

## 2. ¿Qué es integrar y por qué usar el azar?

### 2.1 Integrar = medir un área

En matemáticas, "integrar una función" significa, en el fondo, **medir el área
que queda debajo de su curva**. Por ejemplo, el área bajo cierta curva entre 0 y
1 vale exactamente π (3.14159...). Para algunas funciones sabemos el resultado
exacto con fórmulas; para otras, no, y hay que estimarlo.

### 2.2 El método Monte Carlo: medir con dardos

Imagina que quieres saber el área de una figura rara dibujada dentro de un
cuadrado de 1×1 metro. Un truco:

1. Lanzas **muchísimos dardos al azar** dentro del cuadrado.
2. Cuentas **qué fracción cae dentro de la figura**.
3. Esa fracción, multiplicada por el área del cuadrado, te da el área de la
   figura.

Cuantos más dardos lances, más preciso es el resultado. Eso es el **método Monte
Carlo**: usar números al azar para estimar algo que sería difícil de calcular
directamente. El nombre viene del casino de Montecarlo, por lo del azar.

En nuestro proyecto, cada "dardo" es un punto aleatorio, y "N" es el número de
dardos. Usamos N desde mil (10³) hasta mil millones (10⁹).

### 2.3 La regla del error: más dardos, menos error (pero con rendimientos decrecientes)

Hay una ley importante en Monte Carlo: **el error baja proporcional a 1/√N**.
En palabras simples: si quieres **10 veces menos error**, necesitas **100 veces
más dardos**. Por eso hace falta lanzar tantísimos, y por eso la velocidad del
cálculo importa tanto. Nuestros experimentos confirman esta ley.

---

## 3. ¿Qué es una CPU y qué es una GPU? (y por qué compararlas)

### 3.1 La CPU: el chef experto

La **CPU** (el procesador principal) es como un chef muy rápido y hábil, pero
que cocina **un plato a la vez** (bueno, unos pocos a la vez). Hace cada tarea
muy rápido, una tras otra. Si tiene que lanzar un millón de dardos, los lanza
**uno por uno**, secuencialmente.

### 3.2 La GPU: los mil cocineros

La **GPU** (la tarjeta gráfica) es como tener **miles de cocineros** más
sencillos trabajando **al mismo tiempo**. Cada uno solo, individualmente, es más
lento que el chef, pero son tantos que, si la tarea se puede repartir, acaban
mucho antes. La GPU puede lanzar **miles de dardos a la vez, en paralelo**.

Las tarjetas gráficas se inventaron para dibujar videojuegos (calcular el color
de millones de píxeles a la vez), pero resulta que ese mismo "poder de hacer
muchas cosas iguales a la vez" sirve para ciencia: simulaciones, física, etc.

### 3.3 Entonces, ¿la GPU siempre gana?

**No, y ese es justo el punto interesante del proyecto.** Montar a los mil
cocineros tiene un costo fijo: hay que repartirles la tarea, esperar a que todos
terminen y juntar sus resultados. Si la tarea es pequeña (lanzar solo 1000
dardos), ese costo de organización es mayor que el trabajo en sí, y **el chef
solo (la CPU) termina antes**. La GPU solo compensa cuando hay **muchísimo**
trabajo que repartir.

Nuestro proyecto mide **exactamente dónde está ese punto de equilibrio**.

---

## 4. Las herramientas que usamos (explicadas)

- **C++**: el lenguaje de programación en el que está escrito todo. Es un
  lenguaje rápido, muy usado en cálculo científico.
- **CUDA**: la "extensión" de C++ de la empresa NVIDIA que permite escribir
  programas que corren **dentro de la GPU**. Sin CUDA no podríamos darle órdenes
  a la tarjeta gráfica.
- **cuRAND**: una librería de NVIDIA que **genera números al azar dentro de la
  GPU**, muy rápido y en paralelo. Es nuestra "máquina de lanzar dardos" en la
  tarjeta gráfica.
- **cuBLAS**: otra librería de NVIDIA, especializada en operaciones matemáticas
  con vectores y matrices. La usamos para **una forma alternativa de sumar** los
  resultados, y comparar si es más rápida que la nuestra (lo fue... al revés:
  ver sección 6).
- **`<random>`**: la "máquina de lanzar dardos" estándar de C++, pero para la
  CPU. Así comparamos manzanas con manzanas: dardos en GPU vs dardos en CPU.
- **Docker**: una especie de "caja" que empaqueta el programa con **todo lo que
  necesita** para funcionar (librerías, compilador, etc.). Así, quien quiera
  probar el proyecto no tiene que instalar nada a mano: abre la caja y funciona.
  El profesor pidió entregarlo así para evitar el clásico "en mi computador sí
  servía".

---

## 5. ¿Qué calculamos exactamente? (los 4 "dardos")

Probamos con cuatro funciones distintas (las llamamos "integrandos"), todas con
una respuesta exacta conocida, para poder verificar que nuestro programa acierta:

| Nombre          | Qué calcula (en simple)                        | Respuesta exacta |
|-----------------|------------------------------------------------|------------------|
| `quarter_circle`| El área de un cuarto de círculo → da π          | 3.14159...       |
| `exp_x`         | El área bajo la curva e^x entre 0 y 1           | 1.71828...       |
| `sum_coords`    | Un promedio en 6 dimensiones                    | 3.0              |
| `unit_ball`     | El "volumen" de una esfera en 4 dimensiones     | ≈ 0.308          |

Las dos primeras son en 1 dimensión (fáciles de imaginar: área bajo una curva).
Las dos últimas son en **varias dimensiones** (4D y 6D), imposibles de dibujar
pero que la computadora maneja igual. Las incluimos porque pasan algo
interesante (sección 6).

---

## 6. Qué descubrimos (los resultados, en cristiano)

### 6.1 El punto de equilibrio: ~1 millón de dardos

Para las funciones en 1 dimensión, **la GPU empieza a ganarle a la CPU cuando
lanzamos alrededor de 1 millón de dardos** (N ≈ 10⁶). Con menos dardos, conviene
la CPU; con más, conviene la GPU.

### 6.2 Cuanto más difícil el cálculo, antes gana la GPU

Para las funciones en 4D y 6D, la GPU gana **antes**, con solo ~100 mil dardos
(N ≈ 10⁵). ¿Por qué? Porque en más dimensiones, cada dardo da más trabajo
(hay que generar más números al azar y hacer más cuentas por dardo). Y repartir
trabajo entre muchos cocineros compensa más cuanto más trabajo hay. En resumen:
**la GPU brilla más cuando el cálculo es más pesado.**

### 6.3 La GPU puede ser hasta 26 veces más rápida

Cuando lanzamos **mil millones de dardos** (N = 10⁹), la CPU tardó **9.4
segundos** y la GPU **0.37 segundos**: la GPU fue **~26 veces más rápida**. Pero
ojo, esa ventaja **se estanca**: por más que agrandemos el problema, la GPU no
puede ir mucho más allá de ~26× porque tiene un número limitado de "cocineros"
(nuestra tarjeta, una GTX 1650, tiene 14 grupos de procesamiento).

### 6.4 Nuestra forma de sumar le ganó a la librería "profesional"

Después de lanzar los dardos hay que **sumar todos los resultados**. Probamos
dos maneras:
- La nuestra, escrita a mano (la llamamos "kernel").
- La de la librería profesional cuBLAS.

Sorpresa: **la nuestra fue entre 3 y 53 veces más rápida**. ¿Por qué? Porque
cuBLAS está pensada para otro tipo de uso y, para nuestro caso, tiene un costo
fijo de preparación grande. Nuestra versión suma "sobre la marcha", sin pasos
extra. Es un buen ejemplo de que la herramienta más sofisticada no siempre es la
mejor para cada problema.

### 6.5 Usar números "más chiquitos" (float) no empeoró la precisión

Los números decimales se pueden guardar con más detalle (`double`) o con menos
(`float`, ocupa la mitad de memoria). Probamos los dos y dieron prácticamente el
mismo error. La razón: el error del propio método Monte Carlo (el del azar) es
tan grande que **tapa** la pérdida de detalle de `float`. Además tomamos una
precaución técnica (sumar siempre con la precisión alta) que evita que el error
se acumule.

---

## 7. Cómo encaja todo (el flujo del programa)

1. **Elegimos** una función y un número de dardos N.
2. **La CPU** lanza N dardos uno por uno, suma y mide cuánto tardó.
3. **La GPU** lanza N dardos en paralelo (con cuRAND), suma y mide cuánto tardó,
   separando el tiempo en tres partes: preparar, calcular y traer el resultado.
4. Repetimos para muchos valores de N (de mil a mil millones).
5. Guardamos todo en una tabla (archivo CSV) y hacemos **gráficas** de
   "tiempo vs N" y "error vs N".
6. La gráfica nos muestra el **punto donde las curvas de CPU y GPU se cruzan**:
   ese es el umbral que buscábamos.

Todo esto está empaquetado en Docker, así que se ejecuta con un solo comando.

---

## 8. Glosario rápido

- **Integrar / integral:** medir el área o volumen bajo una función.
- **Monte Carlo:** estimar algo usando muchos números al azar.
- **N:** cuántos puntos aleatorios ("dardos") usamos.
- **CPU:** procesador principal; rápido pero hace pocas cosas a la vez.
- **GPU:** tarjeta gráfica; hace miles de cosas iguales a la vez.
- **CUDA:** lenguaje para programar la GPU (de NVIDIA).
- **cuRAND / cuBLAS:** librerías de NVIDIA (números al azar / operaciones matemáticas).
- **Kernel:** un pedazo de programa que corre dentro de la GPU.
- **Reducción:** el paso de sumar muchos números en uno solo (el total).
- **Speedup:** cuántas veces más rápido es algo frente a otra cosa (CPU vs GPU).
- **Umbral:** el valor de N donde la GPU empieza a convenir más que la CPU.
- **float / double:** números decimales con menos / más detalle.
- **Docker:** caja que empaqueta el programa con todo lo que necesita.
- **CSV:** archivo de tabla (como un Excel sencillo) donde guardamos los números.

---

## 9. En una diapositiva (el resumen para presentar)

- **Qué:** estimamos integrales (áreas/volúmenes) con el método Monte Carlo
  (lanzar dardos al azar).
- **Dónde:** lo hicimos en la CPU y en la GPU, para compararlas.
- **Pregunta:** ¿desde cuántos dardos conviene la GPU?
- **Respuesta:** desde ~1 millón (1D) o ~100 mil (en más dimensiones). La GPU
  llega a ser ~26× más rápida.
- **Extra:** comparamos dos formas de sumar (ganó la nuestra) y dos precisiones
  (dieron casi igual).
- **Cómo se prueba:** un comando de Docker, sin instalar nada.
