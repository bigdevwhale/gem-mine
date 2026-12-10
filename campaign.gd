extends RefCounted

const STATIONS := 12
const FIELDS_PER_JOB := 3
const FIELDS_PER_STATION := 20
const LENGTH := STATIONS*FIELDS_PER_STATION
const NAMES = [
	"Немой перегон","Горячие рельсы","Узел связи","Клешнерез",
	"Лес фонарей","Грибная почта","Последний паром","Грибная мать",
	"Стылый звон","Часовая шахта","Зимовье","Звонарь"
]
const OLD_MODES = ["dig","rush","order","crab","dig","order","rush","queen","dig","rush","order","wyrm"]
const GUARDIANS = ["Обходчик","Семафор","Толкач","Клешнерез","Почтмейстер","Паромщик","Грибной баран","Грибная мать","Снегонос","Органист","Ледорез","Звонарь"]
# Six trials, each met four times; every act adds its own.
const PHASES = [
	["queen","crab"],["fuse","wyrm"],["rail","crab"],["fuse","collapse"],
	["crab","rail"],["wyrm","collapse"],["queen","fuse"],["rail","queen"],
	["collapse","fuse"],["queen","wyrm"],["rail","collapse"],["crab","wyrm"]
]
# Phases before 0.7.0, so a fight saved mid-way keeps its trial.
const OLD_PHASES = [
	["queen","crab"],["fuse","wyrm"],["wyrm","crab"],["fuse","crab"],
	["crab","queen"],["wyrm","fuse"],["queen","fuse"],["wyrm","queen"],
	["crab","fuse"],["queen","wyrm"],["fuse","queen"],["crab","wyrm"]
]
const JOBS = ["dig","rush","order","freight","clean","express"]
const JOB_NAMES = {"dig":"Разведка","rush":"Срочный груз","order":"Заказ станции","freight":"Тяжёлый состав","clean":"Точная добыча","express":"Спецпочта"}
const ACTS = ["Медный перегон","Корневая почта","Ледяная линия"]
const STORY = [
	"Вагонетка вернулась без шахтёров. Внутри Лада нашла записку про третий колокол. За ответом придётся спускаться в шахту.",
	"За поворотом уже гудит поезд. Машинист притормозит у платформы ровно настолько, чтобы Лада успела погрузить самоцветы.",
	"Телеграфист оставил Ладе обрывок ленты. На нём одно слово. Клешнерез. В будке пусто, а на рельсах видны глубокие царапины.",
	"Клешнерез прижал клешнёй сигнальный молот. Лада приметила на панцире четыре медные застёжки. Каждая отщёлкивается от удара самоцветом.",
	"Дальше рельсы петляют между светящимися грибами. Лада останавливается у каждого и слушает. Вдруг отзовётся кто-нибудь из своих?",
	"Здесь письма прячут в янтаре, а для почтальона ставят на камне звезду. На одном конверте Лада узнаёт знакомый почерк.",
	"Паромщик отвязывает канат. На том берегу ждут руду, и он согласен взять груз Лады, пока паром ещё у причала.",
	"У Грибной матери под шляпкой дрожат два янтарных кокона. Внутри шевелятся светлячки. Похоже, они знают дорогу дальше.",
	"Светлячки привели Ладу на замёрзшую станцию. За мутным льдом темнеют вагоны. Из последнего кто-то стучит.",
	"На станции снова тикают часы. У Лады есть время до первого звонка, чтобы отправить топливо тем, кто застрял в поезде.",
	"Смотритель спрятал в зимовье камертон. Его футляр вмёрз в камень. На льду ещё видна метка — медная звезда.",
	"Ледяной Звонарь обвился вокруг троса и уснул. Лада достаёт камертон. Трёх верных нот хватит, чтобы его разбудить."
]
const ENDINGS = [
	"Лада ударила молотом по рельсу. Из тоннеля ответили двумя короткими ударами. Значит, смена жива.",
	"Светлячки выбрались из янтаря и полетели вдоль рельсов. Лада поспешила следом, к замёрзшей станции.",
	"К утру поезд выбрался на поверхность. Вся смена дома. А за старой станцией рельсы уходят ещё глубже."
]

static func index(depth: int) -> int:
	return floori(posmod(depth-1,LENGTH)/float(FIELDS_PER_STATION))

static func act(depth: int) -> int:
	return floori(index(depth)/4.0)

static func local_field(depth: int) -> int:
	return posmod(depth-1,FIELDS_PER_STATION)+1

static func mode_at(depth: int) -> String:
	var field := local_field(depth)
	var station := index(depth)
	if field>18:
		return PHASES[station][field-19]
	var job := floori((field-1)/3.0)
	# Every station opens with scouting, then rotates the other five jobs.
	return "dig" if job==0 else JOBS[1+posmod(job-1+station,5)]

static func is_boss(mode: String) -> bool:
	return mode in ["crab","queen","wyrm","fuse","rail","collapse"]

static func reward_at(depth: int) -> bool:
	var field := local_field(depth)
	return field==20 or (field<=18 and field%3==0)

static func chapter_end(depth: int) -> bool:
	return local_field(depth)==20 and index(depth)%4==3

static func job_start(depth: int) -> int:
	var field := local_field(depth)
	return depth-field+(19 if field>=19 else 1+3*floori((field-1)/3.0))

static func old_position(depth: int, paid: bool, old_boss: bool) -> int:
	return (depth-1)*FIELDS_PER_STATION+(20 if old_boss else (18 if paid else 1))
