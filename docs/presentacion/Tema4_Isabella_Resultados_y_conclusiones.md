# Tema 4 — Los resultados y conclusiones (cierre)

**Presenta: Isabella**
**Duración sugerida: 4-5 minutos. Eres quien CIERRA la presentación.**

> Tu papel: mostrar qué descubrimos y rematar con las conclusiones. Eres la que
> deja la última impresión, así que apóyate en los números concretos y las
> gráficas. Al terminar, el público debe saber la RESPUESTA a la pregunta que
> planteó Joffer.

---

## Enlace con lo anterior (cómo empezar)

"Sergio nos contó cómo construimos y medimos todo. Ahora viene lo mejor: ¿qué
encontramos? ¿Desde cuántos dardos conviene la GPU? Aquí están los resultados,
todos obtenidos en una tarjeta NVIDIA GTX 1650 de verdad."

> **Apoyo visual:** mientras hablas, muestra las gráficas de la carpeta
> `results/` (por ejemplo `time_vs_N_quarter_circle_d1.png`). La de tiempo vs N
> muestra el cruce de las dos curvas; es muy visual.

---

## Lo que tienes que lograr que entiendan

1. El umbral: desde cuántos dardos conviene la GPU.
2. Que en más dimensiones la GPU gana antes.
3. El speedup máximo (~26 veces) y que se estanca.
4. Dos hallazgos extra: forma de sumar, y float vs double.

---

## 1. El resultado principal: el punto de equilibrio

**Qué decir:**

"Para las funciones en una dimensión, la GPU empieza a ganarle a la CPU cuando
lanzamos alrededor de **un millón de dardos**. Con menos dardos conviene la CPU;
con más, conviene la GPU. Ese es el **umbral** que buscábamos, la respuesta a la
pregunta de Joffer."

| Función           | Dimensión | Umbral (cuándo gana la GPU) |
|-------------------|-----------|-----------------------------|
| Cuarto de círculo | 1         | ~1.000.000 dardos           |
| e^x               | 1         | ~1.000.000 dardos           |
| Suma en 6D        | 6         | ~100.000 dardos             |
| Esfera en 4D      | 4         | ~100.000 dardos             |

---

## 2. Cuanto más difícil el cálculo, antes gana la GPU

**Qué decir:**

"Fíjense en algo interesante: las funciones en 4 y 6 dimensiones hacen que la GPU
gane **mucho antes**, con solo cien mil dardos. ¿Por qué? Porque en más
dimensiones **cada dardo da más trabajo** (más números al azar, más cuentas). Y
repartir trabajo entre muchos cocineros compensa más cuanto más trabajo hay. En
resumen: **la GPU brilla más cuando el cálculo es más pesado.**"

---

## 3. El speedup máximo: hasta 26 veces más rápida

**Qué decir:**

"Cuando llevamos esto al extremo, **mil millones de dardos**, la CPU tardó **9.4
segundos** y la GPU solo **0.37 segundos**: la GPU fue **26 veces más rápida**.

Pero ojo con un detalle: esa ventaja **se estanca**. Por más que agrandemos el
problema, la GPU no pasa mucho de 26 veces, porque tiene un número limitado de
unidades de trabajo. Nuestra tarjeta, la GTX 1650, tiene 14 grupos de
procesamiento; una tarjeta más potente llegaría más lejos."

**Número para recordar y decir con énfasis: 26 veces más rápida.**

---

## 4. Dos hallazgos extra (dan puntos por rigurosos)

### 4.1 Nuestra forma de sumar le ganó a la librería profesional

"Después de lanzar los dardos hay que **sumar** todos los resultados. Probamos
dos formas: una escrita por nosotros, y otra usando la librería profesional
cuBLAS. Sorpresa: **la nuestra fue entre 3 y 53 veces más rápida**, porque cuBLAS
tiene un costo fijo de preparación grande y, para nuestro caso, no compensa.
Buena lección: la herramienta más sofisticada no siempre es la mejor para cada
problema."

### 4.2 Números "chiquitos" (float) no empeoraron la precisión

"Los decimales se pueden guardar con más detalle (lo llamamos `double`) o con
menos (`float`, que ocupa la mitad). Probamos los dos y dieron casi el mismo
error. ¿Por qué? Porque el error del propio azar es tan grande que **tapa** la
pérdida de detalle del `float`. Además tomamos una precaución para que el error
no se acumulara."

(Si vas corto de tiempo, puedes mencionar solo el 4.1, que es el más vistoso.)

---

## 5. Conclusiones (el cierre de TODA la presentación)

Di esto despacio, es el remate del grupo entero:

**Qué decir:**

"Para cerrar, lo que aprendimos:

1. **Sí hay un punto de equilibrio claro:** por debajo de él la GPU estorba
   (manda el costo de organización), por encima acelera muchísimo (manda el
   paralelismo).
2. Ese punto está en **~1 millón de dardos** en 1D, y **antes** cuanto más
   pesado es el cálculo.
3. La GPU llegó a ser **26 veces más rápida**, con un techo por su hardware.
4. Y comprobamos que el método converge como la teoría predice.

En pocas palabras: **la tarjeta gráfica vale la pena cuando el problema es
grande; para problemas chicos, el procesador normal es mejor.**"

---

## Posibles preguntas del público (y respuesta corta)

- **"¿Entonces siempre deberíamos usar GPU para cálculos?"** → No; solo cuando el
  problema es suficientemente grande y se puede paralelizar. Para cosas pequeñas,
  la CPU es más rápida y más simple.
- **"¿26 veces es mucho o poco?"** → Para una tarjeta de gama baja como la GTX
  1650, está muy bien. Tarjetas profesionales aceleran cientos de veces.
- **"¿El resultado del azar es confiable?"** → Sí; validamos contra las
  respuestas exactas conocidas y el error baja tal como predice la teoría.
- **"¿Por qué se estanca en 26x?"** → Porque la GPU tiene un número fijo de
  unidades; una vez saturada de trabajo, no puede ir más rápido.

---

## Tu resumen en una frase

"La GPU vale la pena desde ~1 millón de dardos y llega a ser 26 veces más rápida;
para problemas chicos, gana la CPU."
