# Tema 2 — CPU vs GPU: la idea de fondo

**Presenta: Joffer**
**Duración sugerida: 3-4 minutos. Vas DESPUÉS de María Paula.**

> Tu papel: explicar la diferencia entre el procesador normal (CPU) y la tarjeta
> gráfica (GPU), por qué la GPU sirve para lanzar dardos, y el gran matiz: la GPU
> NO siempre gana. Dejas planteada la pregunta central del proyecto, que Isabella
> responderá con números al final.

---

## Enlace con lo anterior (cómo empezar)

"María Paula nos dijo que hay que lanzar muchísimos dardos y que la velocidad
importa. Pues bien: tenemos dos 'máquinas' para lanzar dardos, y son muy
distintas. Veamos cuál conviene."

---

## Lo que tienes que lograr que entiendan

1. Qué es una CPU (el chef) y qué es una GPU (los mil cocineros).
2. Por qué la GPU es buena para este tipo de problema.
3. **Que la GPU no siempre gana** (el costo de organizar el trabajo).
4. La pregunta central: ¿desde cuántos dardos conviene la GPU?

---

## 1. La CPU: el chef experto

**Qué decir:**

"La **CPU** es el procesador principal del computador, el 'cerebro' de siempre.
Piénsenla como un **chef muy rápido y hábil, pero que cocina un plato a la vez**.
Hace cada tarea muy rápido, una tras otra. Si tiene que lanzar un millón de
dardos, los lanza **uno por uno**, en fila."

---

## 2. La GPU: los mil cocineros

**Qué decir:**

"La **GPU** es la **tarjeta gráfica**. En vez de un chef experto, imagínense
**miles de cocineros más sencillos trabajando todos al mismo tiempo**. Cada uno,
por separado, es más lento que el chef; pero son tantos que, si la tarea se puede
repartir, terminan mucho antes. La GPU puede lanzar **miles de dardos a la vez,
en paralelo**."

**Dato interesante para enganchar:**

"Las tarjetas gráficas se inventaron para los videojuegos: calcular el color de
millones de píxeles a la vez. Resulta que ese mismo poder de 'hacer muchas cosas
iguales al tiempo' sirve también para la ciencia, y eso es lo que aprovechamos
aquí."

---

## 3. El punto clave: la GPU NO siempre gana

Este es el concepto más importante de tu parte. Recálcalo.

**Qué decir:**

"Uno pensaría que la GPU, con sus miles de cocineros, siempre gana. Pero no, y
ese es justo lo interesante del proyecto. Montar a los mil cocineros tiene un
**costo fijo de organización**: hay que repartirles la tarea, esperar a que todos
terminen y juntar sus resultados.

Si la tarea es pequeña (lanzar solo mil dardos), ese costo de organización pesa
más que el trabajo en sí, y **el chef solo, la CPU, termina antes**. La GPU solo
compensa cuando hay **muchísimo** trabajo que repartir."

**Analogía extra si quieres reforzar:** "Es como pedir una pizza: si solo quieres
una porción, es más rápido hacerla tú que llamar, pedir y esperar al domicilio.
Pero si tienes que alimentar a 500 personas, claramente conviene la pizzería."

---

## 4. La pregunta central del proyecto

**Qué decir:**

"Entonces la pregunta que respondemos en este proyecto es muy concreta:

> **¿A partir de cuántos dardos (qué valor de N) conviene usar la tarjeta gráfica
> en lugar del procesador normal?**

A ese punto de equilibrio lo llamamos el **umbral**. Para medirlo con justicia,
le tomamos el tiempo a la CPU y a la GPU lanzando la misma cantidad de dardos, y
vemos cuándo la GPU se vuelve más rápida. Los detalles técnicos de cómo lo
medimos los explica Sergio, y los números finales los da Isabella."

---

## Cierre de tu parte (el "pase" al siguiente)

"Ya entendemos la idea: CPU como un chef, GPU como mil cocineros, y queremos
saber cuándo conviene cada uno. Ahora Sergio nos cuenta con qué herramientas lo
construimos y cómo hicimos para que esto funcione en cualquier computador."

---

## Posibles preguntas del público (y respuesta corta)

- **"¿Entonces la GPU es mejor que la CPU?"** → No en general; es mejor solo para
  tareas grandes que se pueden partir en muchos pedazos iguales. Para tareas
  pequeñas o que van paso a paso, la CPU gana.
- **"¿La CPU no tiene también varios núcleos?"** → Sí, unos pocos (como varios
  chefs). Pero la GPU tiene miles de unidades; es otra escala. Nosotros usamos la
  CPU de forma secuencial como punto de comparación base.
- **"¿Cualquier problema se puede acelerar con GPU?"** → No. Solo los que se
  dejan repartir en muchas partes independientes, como lanzar dardos. Lanzar un
  dardo no depende del anterior, por eso se paraleliza bien.

---

## Tu resumen en una frase

"La CPU es un chef que va uno por uno; la GPU son mil cocineros en paralelo, pero
solo conviene cuando hay muchísimo trabajo: buscamos ese punto de equilibrio."
