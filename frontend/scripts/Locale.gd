extends Node
var language: String="uk"
var snapshot: Dictionary={}
var session_id: String=str(Time.get_unix_time_from_system())+"_"+str(Time.get_ticks_usec())
const METHOD_UK={"Calibrated linear formula":"Калібрована лінійна формула","PCHIP":"Інтерполяція PCHIP","Hybrid PINN":"Гібридна PINN","Taylor (no NN)":"Тейлор без нейромережі","Analytic formula":"Аналітична формула","Direct PINN":"Пряма PINN","Finite difference FTCS":"Скінченні різниці FTCS","PINN inverse":"Обернена PINN","Classical inverse":"Калібрована фізика","Nominal physics":"Формула без калібрування","Small-angle formula":"Формула малих коливань","Ideal ODE":"Ідеальне ЗДР","Calibrated ODE":"Каліброване ЗДР","Data-only NN":"Нейромережа без фізики","IDW only":"Інтерполяція IDW","Analytic":"Аналітичний розв’язок","Analytical":"Аналітичний розв’язок","Neural flow":"Нейронна схема","PINN surrogate":"Сурогат PINN","Taylor baseline":"Схема Тейлора","Calibrated ODE + effective L":"Каліброване ЗДР + ефективна довжина","Fourier regression":"Гармонічна регресія","Fourier ridge":"Гармонічна регресія","ODE + effective length":"ЗДР + ефективна довжина","Physics":"Фізична нев’язка","Reference":"Еталон","Training":"Навчання","PINN total":"PINN • повні втрати","PINN data":"PINN • втрати даних","Data-only NN total":"НМ • повні втрати","Data-only NN data":"НМ • втрати даних"}
const PARAMETERS={"quadratic_damping":["Квадратичний опір, кг/м","Quadratic damping, kg/m"],"equilibrium":["Рівновага, м","Equilibrium, m"],"mass":["Маса, кг","Mass, kg"],"stiffness":["Жорсткість, Н/м","Stiffness, N/m"],"damping":["Демпфування, кг/с","Damping, kg/s"],"amplitude":["Амплітуда","Amplitude"],"duration":["Тривалість, с","Duration, s"],"diffusivity":["Температуропровідність, 10⁻⁴ м²/с","Diffusivity, 10⁻⁴ m²/s"],"alpha":["Температуропровідність, безрозмірна","Diffusivity, dimensionless"],"ambient":["Фон, °C","Ambient, °C"],"speed":["Швидкість, м/с","Speed, m/s"],"angle":["Кут, °","Angle, °"],"gravity":["Тяжіння, м/с²","Gravity, m/s²"],"height":["Висота, м","Height, m"],"length":["Довжина, м","Length, m"],"drag":["Опір, кг/м","Drag, kg/m"],"initial_speed":["Початкова швидкість, м/с","Initial speed, m/s"],"resistance":["Опір, кОм","Resistance, kΩ"],"capacitance":["Ємність, мФ","Capacitance, mF"],"voltage":["Напруга, В","Voltage, V"],"initial_fraction":["Початкова частка заряду","Initial charge fraction"],"wave_speed":["Швидкість хвилі, м/с","Wave speed, m/s"],"radius":["Радіус, DU","Radius, DU"],"mu":["Гравітаційний параметр, DU³/TU²","Gravitational parameter, DU³/TU²"],"velocity_ratio":["Відношення швидкостей","Velocity ratio"]}
func _ready() -> void:
	var cfg=ConfigFile.new()
	if cfg.load("user://preferences.cfg")==OK: language=str(cfg.get_value("interface","language","uk"))
	if language not in ["uk","en"]: language="uk"
	TranslationServer.set_locale(language)
func t(uk: String,en: String) -> String:
	return uk if language=="uk" else en
func method(key: String) -> String:
	return str(METHOD_UK.get(key,key)) if language=="uk" else key
func parameter(key: String) -> String:
	if not PARAMETERS.has(key): return key
	return str(PARAMETERS[key][0 if language=="uk" else 1])
func mode(key: String) -> String:
	match key:
		"gap": return t("Великий пропуск","Large gap")
		"sparse": return t("Рідкі спостереження","Sparse observations")
		"tail": return t("Прогноз кінця","Tail prediction")
	return key
func toggle_language() -> void:
	language="en" if language=="uk" else "uk"
	TranslationServer.set_locale(language)
	var cfg=ConfigFile.new(); cfg.set_value("interface","language",language); cfg.save("user://preferences.cfg")
func error_message(key: String) -> String:
	match key:
		"oscillator_scale_ambiguity": return t("Маса й жорсткість одночасно невідомі: зміщення визначає лише відношення c/m і k/m. Задайте хоча б одну з цих величин.","Mass and stiffness are both unknown: displacement identifies only c/m and k/m. Specify at least one of these quantities.")
		"insufficient_identification_data": return t("Недостатньо незалежних вимірювань для оцінювання всіх невідомих.","Insufficient independent observations to identify all unknowns.")
		"all_other_parameters_required": return t("Задайте всі фізичні параметри, крім шуканого.","Specify every physical parameter except the target.")
		"invalid_time_order": return t("Час має бути невід’ємним і строго зростати.","Time must be nonnegative and strictly increasing.")
		"invalid_duration": return t("Час вимірювань виходить за межі моделі або заданої тривалості.","Observation time exceeds the model domain or specified duration.")
		"invalid_observations": return t("Потрібно 8–512 скінченних пар час–значення.","8–512 finite time–value pairs are required.")
		"invalid_plate_observations": return t("Потрібно 12–2048 різних точок (t, x, y, T); t, x, y у [0; 1].","12–2048 distinct (t, x, y, T) points are required; t, x, y in [0, 1].")
		"invalid_known_parameters": return t("Некоректні відомі параметри або вихід за навчальний діапазон.","Invalid known parameters or outside the training domain.")
	return t("Не вдалося виконати розрахунок. Перевірте формат даних, фізичні параметри та доступність локального ядра.","Calculation failed. Check the input format, physical parameters and local solver availability.")

func model_name(key: String) -> String:
	var names: Dictionary={"oscillator":t("Підвіска","Suspension"),"heat":t("Стрижень","Heat rod"),"plate2d":t("Пластина","Plate"),"projectile":t("Балістика","Projectile"),"pendulum":t("Маятник","Pendulum"),"drag":t("Опір повітря","Air resistance"),"circuit":t("RC-коло","RC circuit"),"wave":t("Струна","String"),"orbit":t("Орбіта","Orbit")}
	return str(names.get(key,key))
func channel(value: String) -> String:
	if language!="uk": return value
	return value.replace("at midpoint","у центрі").replace("midpoint","центр").replace("center","центр").replace("distance","відстань").replace("rad/s","рад/с").replace("rad","рад").replace("m/s","м/с").replace("(m)","(м)").replace("(V)","(В)")
