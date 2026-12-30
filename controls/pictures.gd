extends RefCounted

# Small line drawings for the tiles: how a pose stands and how a face looks.
const UI = preload("res://style.gd")
const BODY := "M9.9 4A2.1 2.1 0 1 0 14.1 4A2.1 2.1 0 1 0 9.9 4 M12 7.6V14.4 M12 14.4 9.6 22 M12 14.4 14.4 22 "
const ARMS := {
	"":"M12 8.4 9 14.4 M12 8.4 15 14.4",
	"Руки на поясі":"M12 8.4 7.2 11 10.8 14 M12 8.4 16.8 11 13.2 14",
	"Рука на поясі":"M12 8.4 7.2 11 10.8 14 M12 8.4 15 14.4",
	"Привітання":"M12 8.4 9 14.4 M12 8.4 17 9 18.2 3.6",
	"Задума":"M12 8.4 8 12.4 15 12.6 M12 8.4 16 12 13.6 6.8",
	"Руки за спиною":"M12 8.4 8.6 11 9.6 13.6 M12 8.4 15.4 11 14.4 13.6",
	"Руки складені":"M12 8.4 7.6 11 14.6 12.4 M12 8.4 16.4 11 9.4 12.4",
	"Реверанс":"M12 8.4 7.6 12 4.6 13 M12 8.4 16.4 12 19.4 13 M12 14.4 6.4 19H17.6Z",
	"Перемога":"M12 8.4 7.2 11 10.8 14 M12 8.4 17 9.6 17.2 5 M15.8 2.4 17.2 5 18.8 2.6",
	"Потягнутися":"M12 8.4 7.4 5 9.8 1 M12 8.4 16.6 5 14.2 1",
	"Т-поза":"M3.6 8.4H20.4"
}
const HEAD := "M2.4 12A9.6 9.6 0 1 0 21.6 12A9.6 9.6 0 1 0 2.4 12 "
const FACES := {
	"Спокій":"M8.4 10V10.4 M15.6 10V10.4 M9 15.6H15",
	"Усмішка":"M8.4 9.8V10.4 M15.6 9.8V10.4 M8.2 14.6Q12 18.4 15.8 14.6",
	"Радість":"M6.8 10.4Q8.4 8.2 10 10.4 M14 10.4Q15.6 8.2 17.2 10.4 M8 14H16Q15.4 18.4 12 18.4T8 14Z",
	"Здивування":"M8.4 9V10.4 M15.6 9V10.4 M6.8 6.6 9.4 6 M17.2 6.6 14.6 6 M10.2 15.8A1.8 2.1 0 1 0 13.8 15.8A1.8 2.1 0 1 0 10.2 15.8",
	"Смуток":"M8.4 11V11.4 M15.6 11V11.4 M6.6 9 9.4 7.8 M17.4 9 14.6 7.8 M8.6 17.2Q12 13.8 15.4 17.2",
	"Сердита":"M8.4 11V11.4 M15.6 11V11.4 M6.6 7.6 9.8 9.4 M17.4 7.6 14.2 9.4 M9 16.6Q12 14.8 15 16.6"
}

static func line(path: String, size: int, thick: float) -> Texture2D:
	return UI.texture('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><path d="%s" stroke="#fff" stroke-linecap="round" stroke-linejoin="round" stroke-width="%s" fill="none"/></svg>'%[size,size,path,thick])

static func pose(key: String) -> Texture2D:
	return line(BODY+ARMS.get(key,ARMS[""]),34,1.35)

static func face(key: String) -> Texture2D:
	return line(HEAD+FACES.get(key,FACES["Спокій"]),30,1.4)
