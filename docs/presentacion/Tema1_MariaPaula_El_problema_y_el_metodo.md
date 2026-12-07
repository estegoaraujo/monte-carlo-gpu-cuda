# Tema 1 — El problema y el método (introducción)

**Presenta: María Paula**
**Duración sugerida: 3-4 minutos. Eres quien ABRE la presentación.**

> Tu papel: poner a todo el mundo en contexto. Al terminar tu parte, el público
> debe entender *qué* queremos calcular y *cómo* (el método de los dardos), para
> que lo que digan Joffer, Sergio e Isabella tenga sentido.

---

## Lo que tienes que lograr que entiendan

1. Qué significa "integrar" (medir un área o volumen).
2. Qué es el método Monte Carlo (estimar con dardos al azar).
3. Que más dardos = menos error, pero con rendimientos decrecientes.
4. Qué cuatro funciones probamos.

---

## 1. ¿Qué es integrar? (empieza por aquí)

**Qué decir, en simple:**

"En matemáticas, *integrar una función* es básicamente **medir el área que queda
debajo de su curva**. Por ejemplo, el área debajo de cierta curva entre 0 y 1
vale exactamente π. Para algunas funciones existe una fórmula exacta, pero para
otras no, y toca estimar esa área de otra forma."

**Idea clave para el público:** integrar = medir área (o volumen, si hay más
dimensiones).

---

## 2. El método Monte Carlo: medir con dardos

Esta es tu analogía estrella. Explícala despacio, es la que todos recordarán.

**Qué decir:**

"Imaginen que quieren medir el área de una figura rara dibujada dentro de un
cuadrado de 1 por 1 metro. Un truco muy ingenioso es este:

1. Lanzamos **muchísimos dardos al azar** por todo el cuadrado.
2. Contamos **qué fracción de dardos cayó dentro de la figura**.
3. Esa fracción nos dice qué parte del cuadrado ocupa la figura, o sea, su área.

Eso es el método **Monte Carlo**: usar números al azar para estimar algo que
sería difícil de calcular directamente. Se llama así por el casino de
Montecarlo, justamente por lo del azar."

**En nuestro proyecto:** cada dardo es un punto aleatorio, y a la cantidad de
dardos la llamamos **N**. Probamos desde mil dardos hasta mil millones.

---

## 3. La regla del error (importante y fácil de decir)

**Qué decir:**

"Hay una regla clave en Monte Carlo: **mientras más dardos lanzamos, más preciso
es el resultado**. Pero hay un detalle: para tener **10 veces menos error**,
necesitamos **100 veces más dardos**. Por eso hay que lanzar tantísimos, y por
eso la **velocidad** del cálculo se vuelve tan importante... y ahí es donde entra
lo que les contará Joffer sobre la tarjeta gráfica."

(Esa última frase es tu "pase" al Tema 2.)

**Dato bonito si te preguntan:** la fórmula es que el error baja como 1 dividido
por la raíz de N. No hace falta decir la fórmula; con "10 veces menos error pide
100 veces más dardos" basta.

---

## 4. Las cuatro funciones que probamos

**Qué decir:**

"Para estar seguros de que el programa funciona bien, elegimos cuatro funciones
cuya respuesta exacta ya conocemos, y así podemos comprobar que nuestro programa
acierta. Dos son sencillas, en una dimensión, y dos son en varias dimensiones."

| La probamos    | Qué calcula (en simple)              | Respuesta exacta |
|----------------|--------------------------------------|------------------|
| Cuarto de círculo | Un área que da como resultado π   | 3.14159...       |
| e^x            | El área bajo esa curva entre 0 y 1   | 1.71828...       |
| Suma en 6D     | Un promedio en 6 dimensiones         | 3.0              |
| Esfera en 4D   | El "volumen" de una esfera en 4D     | ≈ 0.308          |

"Las dos últimas son en 4 y 6 dimensiones: imposibles de dibujar, pero la
computadora las maneja igual. Las incluimos porque pasa algo interesante con
ellas, que contará Isabella al final."

---

## Cierre de tu parte (el "pase" al siguiente)

"Entonces, ya sabemos QUÉ queremos calcular (áreas con dardos al azar) y que
necesitamos lanzar muchísimos dardos. La siguiente pregunta es: ¿con qué los
lanzamos más rápido, con el procesador normal o con la tarjeta gráfica? Eso nos
lo explica Joffer."

---

## Posibles preguntas del público (y respuesta corta)

- **"¿Por qué usar azar en vez de una fórmula?"** → Porque para muchas funciones
  no hay fórmula sencilla, sobre todo en varias dimensiones; los dardos siempre
  funcionan.
- **"¿Los dardos son de verdad al azar?"** → Son números "pseudoaleatorios":
  los genera la computadora con un método que imita muy bien el azar.
- **"¿Por qué esas cuatro funciones?"** → Porque sabemos su respuesta exacta y
  así validamos que el programa no se equivoca.

---

## Tu resumen en una frase

"Queremos medir áreas y volúmenes lanzando dardos al azar (Monte Carlo); mientras
más dardos, más preciso, y por eso la velocidad importa."
