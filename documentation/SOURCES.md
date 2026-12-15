# Реєстр формул і джерел для курсової

Позначення F/M/D використовуються в довідці Godot. Це внутрішні стабільні ідентифікатори, не остаточна нумерація бібліографії курсової. Повний раніше погоджений список 25 джерел не вдалося відновити; цей реєстр не замінює його. Джерела з датою до 13.12.2021 наведені для перевірки базових рівнянь, а не як такі, що виконують п'ятирічне обмеження.

| Код | Джерело | Прив'язка до реалізації | Статус |
|---|---|---|---|
| F1 | OpenStax University Physics vol. 1, §15.5; https://openstax.org/books/university-physics-volume-1/pages/15-5-damped-oscillations | Осцилятор; `physics.py:rhs` | Відкритий розділ, рівняння підтверджене. Видання 2016, фундаментальне. |
| F2 | Boyce W. E., DiPrima R. C., Meade D. B. Elementary Differential Equations and Boundary Value Problems, 12th ed., Wiley, 2022. ISBN 9781119820512. https://www.wiley-vch.de/en/areas-interest/mathematics-statistics/mathematics-16ma/calculus-16ma3/differential-equations-16ma32/elementary-differential-equations-and-boundary-value-problems-978-1-119-82051-2 | Розділи 3, 10, §10.5 — ЗДР, теплопровідність | Верифіковано каталог і зміст; повний текст видання не переглянуто, сторінки не вигадано. |
| F3 | Trench, W. F. Elementary Differential Equations with Boundary Value Problems, §12.1. https://math.libretexts.org/Bookshelves/Differential_Equations/Elementary_Differential_Equations_with_Boundary_Value_Problems_(Trench)/12%3A_Fourier_Solutions_of_Partial_Differential_Equations/12.01%3A_The_Heat_Equation | `physics.py:reference, heat_rate`; `insight.py:_plate_exact`; `custom_inverse.py:plate_value` | Перевірено відкритий розділ, розділення змінних; двомодова пластина — власна контрольна постановка, не дослівно запозичена задача. |
| M1 | Wang S., Sankaran S., Wang H., Perdikaris P. An Expert’s Guide to Training Physics-informed Neural Networks (2023). https://arxiv.org/abs/2308.08468 | `empirical/benchmark.py`, `parametric.py`, `plate.py`; фізична нев’язка, оптимізація | Перевірено метадані й опис препринту, не твердження про відтворення всіх експериментів авторів. |
| M2 | Grossmann T. G., Komorowska U. J., Latz J., Schönlieb C.-B. (2024). Can physics-informed neural networks beat the finite element method? 89(1), 143–174. https://doi.org/10.1093/imamat/hxae011 | Сильні контрольні методи, час і точність | Перевірено статтю; результати авторів не переносяться на власні задачі автоматично. |
| D1 | Xu E. et al. Damped Pendulum Dataset. https://github.com/EnzeXu/Damped_Pendulum_Dataset | `backend/empirical/sample`, `benchmark.py` | Два вбудовані фрагменти 601 точка кожен. Репозиторій описує 45 серій; інші завантажуються окремо. |

## Додаткові перевірені розділи для прямих моделей

- F4 — OpenStax University Physics vol. 1, §4.3, Projectile Motion: https://openstax.org/books/university-physics-volume-1/pages/4-3-projectile-motion (рівноприскорений рух; контактний алгоритм застосунку є окремою постановкою).
- F5 — OpenStax vol. 1, §6.4, Drag Force and Terminal Speed: https://openstax.org/books/university-physics-volume-1/pages/6-4-drag-force-and-terminal-speed (квадратичний опір).
- F6 — OpenStax vol. 1, §13.1: https://openstax.org/books/university-physics-volume-1/pages/13-1-newtons-law-of-universal-gravitation (гравітаційне поле).
- F7 — OpenStax vol. 2, §10.5: https://openstax.org/books/university-physics-volume-2/pages/10-5-rc-circuits (заряд RC).
- F8 — OpenStax vol. 1, §15.4: https://openstax.org/books/university-physics-volume-1/pages/15-4-pendulums (маятник; лінійне та нелінійне наближення).

Ці відкриті підручникові розділи є фундаментальними, а не новою літературою в межах останніх п'яти років. Для струни та контактного алгоритму потрібна остаточна звірка з погодженим переліком. Рівняння і конкретні припущення у довідці відображають код. Фундаментальна монографія/огляд не є джерелом вимірювань. Дані дев’яти контрольних обернених задач синтетичні; лабораторна частина — маятник, пружинний осцилятор та власні вимірювання з неперевіреним походженням.

## D2 — лабораторний пружинний осцилятор

Albin N., Bennett A. G., Chand A. Machine Learning for Modeling in an Elementary Differential Equations Class. CODEE Journal, 20(2), 2026. DOI: https://doi.org/10.5642/codee.QKJJ1808. Дані: https://github.com/nathan-albin/mass-spring-neural-ode/blob/main/data.csv ; авторський блокнот: https://github.com/nathan-albin/mass-spring-neural-ode/blob/main/Learning_a_Nonlinear_Damping_Model.ipynb .

- Автори виміряли масу 545 г, вертикальне положення в метрах і час у секундах; для збільшення опору прикріплено пластину з пінокартону.
- У пакеті: перші 601 з 1494 опублікованих пар, t = 0–20,253 с; значення перенесено без зміни числової точності, формат десяткових чисел нормалізовано. SHA Git blob оригіналу: `6336dad66b9487f472acf3294513200f4b398101`; FNV-1a 32 нормалізованих цілих пар (мс, мкм): `263ea4d6`. Локальний SHA-256 записано у результатах.
- Автори джерела застосовують нейронне ЗДР. Наш незалежний PINN-тест не є відтворенням їхнього нейронного ЗДР: прийнято m x″ + c x′ + d|x′|x′ + k(x−x_eq)=0. Коефіцієнти c, d, k і x_eq оцінюються. Наявні лише виміри положення, не істинні коефіцієнти чи швидкість. Архітектура, частотні ознаки й ініціалізація PINN та НМ без фізики однакові; частоту визначають лише за доступними точками. Фізична нев'язка використовується лише у PINN. Лінійна формула, каліброване нелінійне ЗДР, PCHIP — незалежні алгоритми підбору на тих самих видимих точках.
- `backend/empirical/spring_model.py`, `backend/empirical/spring/codee_first601.csv`, `frontend/demo/inverse_lab/spring_*.json`. Одна серія і три схеми поділу, а не три незалежні лабораторні повтори. PCHIP у прогнозі кінця нестійко екстраполює; крива за замовчуванням вимкнена, похибка у таблиці збережена. Не стверджуємо універсальну перевагу PINN.

Теплові задачі поки є синтетичними контрольними постановками або приймають власні виміри. Експеримент з нагрітим стрижнем із конвекцією (https://pmc.ncbi.nlm.nih.gov/articles/PMC8813594/) не використано як навчальні дані цієї однорідної моделі: інші граничні умови потребують окремої фізичної постановки.

## Розширення обернених постановок

`backend/lab/extended_inverse.py` застосовує вже наявні рівняння F4–F8, а також модель основної моди струни довжини 1 м. Шість нових контрольних постановок: g за висотою вільного польоту (без контактів); L за кутом нелінійного маятника; b за швидкістю падіння; R за напругою RC; c за зміщенням середини струни; μ за координатою y орбіти. Для орбіти прийнято відоме відношення початкової швидкості до кругової, тобто v₀ = q√(μ/r₀); DU і TU — умовні одиниці. Це не відновлення μ за незалежно заданою швидкістю.

У шести задачах використано попередньо навчену фізично інформовану нейронну схему з `parametric.py`, а не нове навчання PINN. Класичний і нейронний методи спочатку перевіряють одну сітку з 33 кандидатів, потім уточнюють оцінку в околі мінімуму. Чутливість до шуму й обсягу даних оцінено на сітці з лінійною інтерполяцією, не повторним навчанням. У власних даних всі інші параметри мають бути задані. Контрольна істина відсутня, тестова похибка вимірюється на виключених точках. Нових лабораторних наборів не додано.

## Current custom inverse extension
`extended_inverse.py:run_multi_custom` allows additional unknowns in pendulum (angle), drag (initial speed), RC (voltage and initial fraction) and string (amplitude). Required physical scales stay fixed. Time horizon may be taken from timestamps. Multistart bounded calibration on identical visible points, Jacobian sensitivity and convergence diagnostics are used; global identifiability is not claimed. `empirical/benchmark.py` includes live effective-length ODE and Fourier ridge baselines. See SCIENTIFIC_AUDIT.md for historical evidence and the limits of its interpretation.
