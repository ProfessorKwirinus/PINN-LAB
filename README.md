# PINN LAB

Застосунок для прямого та оберненого моделювання фізичних процесів із використанням Physics-Informed Neural Networks (PINN).

## Стек

- Python 3.11 / 3.12
- PyTorch, NumPy, SciPy
- FastAPI, Uvicorn
- Godot 4.6, GDScript

## Запуск

Потрібні Python 3.11 або 3.12 та Godot 4.6.
Підтримувані сценарії встановлення: macOS Apple Silicon та Linux.

```bash
bash setup.command
bash start.command
```

Backend: http://127.0.0.1:8771

## Фізичні моделі

1. Балістика
2. Підвіска
3. Маятник
4. Опір повітря
5. Теплопровідність
6. Струна
7. Теплова пластина
8. RC-коло
9. Орбітальна механіка

## Функціонал

- Пряме моделювання фізичних процесів.
- Відновлення невідомих параметрів за спостереженнями.
- Перевірка ідентифікованості параметрів.
- Порівняння PINN із чисельним розв'язком.
- Аналіз похибок і невизначеності.
- Інтерактивна 3D-візуалізація.
- Імпорт CSV та експорт JSON.

## Структура

- `backend/` — фізичні моделі, PINN, API, тести.
- `frontend/` — інтерфейс і 3D-сцени Godot.
- `surrogates/` — ваги навчених моделей.
- `assets_source/` — вихідні 3D-ресурси.
- `research/` — дослідницькі матеріали.
- `all9_training_results/` — результати навчання.
- `all9_research_focus/` — додаткові експерименти.
- `backend/empirical/` — лабораторні дані.
- `documentation/` — документація.
- `tools/` — допоміжні скрипти.

## Тестування

```bash
cd backend
.venv/bin/python -m pytest -q
```

З кореневої папки проєкту:

```bash
bash start.command --self-test
bash start.command --workspace-test
bash start.command --forward-test
```

## Дані

Лабораторні дані використано для маятника та пружини.
Для інших моделей використано чисельні експерименти.

Джерела: [SOURCES.md](documentation/SOURCES.md).
Сторонні матеріали: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Автор

Журавель Данііл
