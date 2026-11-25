# Math in Lede

Write TeX between dollar signs. Inline math sits in the sentence, like the energy of a body at rest, $E = mc^2$, or a sum $\sum_{i=1}^{n} i$.

Display math gets its own line:

$$
\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}
$$

A fenced `math` block works too:

```math
\begin{aligned}
  \nabla \cdot \mathbf{E} &= \frac{\rho}{\varepsilon_0} \\
  \nabla \times \mathbf{B} &= \mu_0 \mathbf{J} + \mu_0 \varepsilon_0 \frac{\partial \mathbf{E}}{\partial t}
\end{aligned}
```

## Not math

Prices stay as text: it costs $5 today and $10 tomorrow. A literal dollar is \$3. Shell variables in code are left alone: `echo $HOME`.

## In a table

| Name      | Formula                          |
| --------- | -------------------------------- |
| Quadratic | $x = \frac{-b \pm \sqrt{b^2-4ac}}{2a}$ |
| Euler     | $e^{i\pi} + 1 = 0$               |
