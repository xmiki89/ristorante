extends Node2D

const ATLAS = preload("res://ristorante/tavola.png")
const SAVE = "user://tavola_v1.json"
const TYPES = ["Italiana", "Indiana", "Cinese", "Giapponese"]
const STARS = [1, 4, 0, 7]
const FOOD = ["Riso", "Mozzarella", "Pomodoro", "Pollo", "Peperoncino", "Basilico", "Uova", "Salmone", "Farina", "Funghi", "Pasta", "Patate"]
const PRICE = [1, 3, 1, 4, 1, 1, 2, 5, 1, 2, 2, 1]
const ITEMS = ["Tavolo", "Sedia", "Piatti", "Posate", "Bacchette", "Forno", "Wok", "Pianta"]
const COST = [45, 20, 12, 10, 8, 85, 65, 20]
const NOTES = ["Fino a 4 sedie", "Accanto a un tavolo", "Set riutilizzabile", "Set per la sala", "Invece delle posate", "Cottura al forno", "Cottura in padella", "Decora la sala"]
const METHOD = ["Freddo", "Forno", "Wok"]
const BOARD = Vector2(48, 125)
const STEP = 96
const DOOR = 40
const INK = Color("203d40")
const TEAL = Color("086659")
const MINT = Color("c8ecda")
const PAPER = Color("fff8e6")
const WHITE = Color("fffef8")
const GOLD = Color("ffbf42")
const CORAL = Color("ec6046")
const SOFT = Color("57726d")
const TINTS = [Color("ffd7b6"), Color("ffe692"), Color("ffc6bd"), Color("bde6d8")]

var cuisine := -1
var day := 1
var money := 450
var board := []
var sets := [0, 0, 0]
var stock := []
var recipes := []
var screen := "home"
var placing := -1
var selected := -1
var moving := -1
var editing := -1
var parts := []
var method := 0
var price := 10
var name_field := LineEdit.new()
var buttons := []
var message := ""
var notice_time := 0.0
var running := false
var speed := 1
var guests := []
var seats := []
var arrival := 0.0
var served := 0
var receipts := 0
var expenses := 0
var closing := false
var close_reason := ""
var clock := 0.0
var checking := false
var font: Font

func _ready():
    font = ThemeDB.fallback_font
    get_viewport().size_changed.connect(fit)
    fit()
    get_tree().auto_accept_quit = false
    add_child(name_field)
    name_field.position = Vector2(805, 128)
    name_field.size = Vector2(400, 60)
    name_field.placeholder_text = "Nome del piatto"
    name_field.max_length = 18
    name_field.add_theme_font_size_override("font_size", 26)
    name_field.add_theme_color_override("font_color", INK)
    name_field.add_theme_color_override("font_placeholder_color", SOFT)
    name_field.add_theme_color_override("caret_color", INK)
    for style in ["normal", "focus"]:
        var background = StyleBoxFlat.new()
        background.bg_color = WHITE
        background.set_corner_radius_all(14)
        background.content_margin_left = 14
        background.set_border_width_all(2)
        background.border_color = TEAL if style == "focus" else MINT
        name_field.add_theme_stylebox_override(style, background)
    name_field.text_submitted.connect(func(_text): name_field.release_focus())
    name_field.hide()
    checking = OS.is_debug_build() and "--verifica-tavola" in OS.get_cmdline_user_args()
    if not checking and FileAccess.file_exists(SAVE):
        var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
        if data is Dictionary and data.has("cuisine"):
            cuisine = int(data.cuisine)
            day = int(data.day)
            money = int(data.money)
            board = data.board.map(func(n): return int(n))
            sets = data.sets.map(func(n): return int(n))
            stock = data.stock.map(func(n): return int(n))
            recipes = data.recipes
            for r in recipes:
                r.method = int(r.method)
                r.price = int(r.price)
                r.parts = r.parts.map(func(n): return int(n))
    setup_updates()

# Release stabili: tag vX.Y.Z, allegato Tavola.apk. Nessuna credenziale nel client.
const VERSION = "1.1.1"
const REPOSITORY = "xmiki89/ristorante"
const UPDATE_CONFIG = "user://tavola_updates.cfg"
var repository = REPOSITORY
var channel_field = LineEdit.new()
var update_http = HTTPRequest.new()
var update_status = "setup"
var release_tag = ""
var download_url = ""
var apk_size = ""

func setup_updates():
    add_child(channel_field)
    channel_field.position = Vector2(856, 359)
    channel_field.size = Vector2(344, 58)
    channel_field.placeholder_text = "utente/repository"
    channel_field.max_length = 180
    channel_field.add_theme_font_size_override("font_size", 22)
    for style in ["normal", "focus"]:
        channel_field.add_theme_stylebox_override(style, name_field.get_theme_stylebox(style))
    for color in ["font_color", "font_placeholder_color", "caret_color"]:
        channel_field.add_theme_color_override(color, name_field.get_theme_color(color))
    channel_field.text_submitted.connect(func(_text): action("connect_repo"))
    channel_field.hide()
    add_child(update_http)
    update_http.timeout = 10
    update_http.body_size_limit = 1048576
    update_http.max_redirects = 0
    update_http.request_completed.connect(on_release)
    if checking:
        return
    var config = ConfigFile.new()
    if repository.is_empty() and config.load(UPDATE_CONFIG) == OK:
        repository = normalize_repo(str(config.get_value("github", "repo", "")))
    check_release()

func normalize_repo(value: String) -> String:
    var slug = value.strip_edges().trim_prefix("https://github.com/").trim_suffix("/").trim_suffix(".git")
    var pattern = RegEx.new()
    pattern.compile("^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}$")
    if pattern.search(slug) == null or slug.get_slice("/", 1) in [".", ".."]:
        return ""
    return slug

func check_release():
    if update_status == "checking":
        return
    download_url = ""
    release_tag = ""
    queue_redraw()
    if repository.is_empty():
        update_status = "setup"
        return
    update_status = "checking"
    var url = "https://api.github.com/repos/" + repository + "/releases/latest"
    var headers = ["Accept: application/vnd.github+json", "User-Agent: Tavola/" + VERSION]
    if update_http.request(url, headers) != OK:
        update_status = "offline"

func compare_release(tag: String) -> int:
    var pattern = RegEx.new()
    pattern.compile("^v?[0-9]{1,8}[.][0-9]{1,8}[.][0-9]{1,8}$")
    if pattern.search(tag) == null:
        return -1
    var available = tag.trim_prefix("v").split(".")
    var local = VERSION.split(".")
    for i in range(3):
        if int(available[i]) != int(local[i]):
            return 1 if int(available[i]) > int(local[i]) else 0
    return 0

func on_release(result, response_code, _headers, body):
    queue_redraw()
    if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
        update_status = "unpublished" if response_code == 404 else "offline"
        return
    var data = JSON.parse_string(body.get_string_from_utf8())
    update_status = "invalid"
    if not data is Dictionary or data.get("draft", false) or data.get("prerelease", false):
        return
    release_tag = str(data.get("tag_name", ""))
    var comparison = compare_release(release_tag)
    if comparison == 0:
        update_status = "current"
        return
    if comparison < 0 or not data.get("assets") is Array:
        return
    var expected = "https://github.com/" + repository + "/releases/download/" + release_tag + "/Tavola.apk"
    for asset in data.assets:
        if not asset is Dictionary or asset.get("name") != "Tavola.apk":
            continue
        var remote = str(asset.get("browser_download_url", ""))
        if remote.to_lower() != expected.to_lower() or not remote.ends_with("/" + release_tag + "/Tavola.apk"):
            continue
        download_url = expected
        apk_size = "%.1f MB" % (float(asset.get("size", 0)) / 1000000.0)
        update_status = "available"
        return

func update_action(cmd):
    match cmd:
        "config":
            if update_status == "checking" or not REPOSITORY.is_empty():
                return
            channel_field.text = repository
            channel_field.show()
            channel_field.grab_focus()
        "cancel_config":
            channel_field.release_focus()
            channel_field.hide()
        "connect_repo":
            var value = normalize_repo(channel_field.text)
            if value.is_empty():
                notify("Inserisci il link GitHub o utente/repository")
                return
            repository = value
            var config = ConfigFile.new()
            config.set_value("github", "repo", repository)
            if config.save(UPDATE_CONFIG) != OK:
                notify("Non posso salvare il collegamento")
            update_action("cancel_config")
            check_release()
        "refresh": check_release()
        "download":
            if update_status == "available" and not download_url.is_empty():
                if OS.shell_open(download_url) != OK:
                    notify("Impossibile aprire il browser")

func fit():
    var area = get_viewport_rect().size
    var ratio = minf(area.x / 1280.0, area.y / 720.0)
    scale = Vector2.ONE * ratio
    position = (area - Vector2(1280, 720) * ratio) * 0.5

func save_game():
    if checking or cuisine < 0:
        return
    # Le ordinazioni ancora da pagare vengono restituite se l'app si interrompe.
    var pantry = stock.duplicate()
    for guest in guests:
        if guest.phase < 3:
            for i in guest.dish.parts:
                pantry[i] += 1
    var file = FileAccess.open(SAVE, FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify({"cuisine":cuisine, "day":day, "money":money,
            "board":board, "sets":sets, "stock":pantry, "recipes":recipes}))
        file.close()
    else:
        notify("Salvataggio non riuscito")

func _notification(what):
    if what == NOTIFICATION_APPLICATION_PAUSED:
        save_game()
    if what == NOTIFICATION_WM_CLOSE_REQUEST:
        save_game()
        get_tree().quit()
    if what == NOTIFICATION_WM_GO_BACK_REQUEST:
        if running:
            action("close")
            return
        if name_field.has_focus():
            name_field.release_focus()
        elif screen == "home" and not channel_field.visible:
            save_game()
            get_tree().quit()
        else:
            action("back")

func change(page):
    channel_field.hide()
    channel_field.release_focus()
    screen = page
    name_field.visible = screen == "create"
    if not name_field.visible:
        name_field.release_focus()
    notice_time = 0
    buttons.clear()
    queue_redraw()

func notify(s):
    message = s
    notice_time = 2.1
    queue_redraw()

func new_game(i):
    cuisine = i
    money = 450
    stock.resize(12)
    stock.fill(0)
    board.resize(45)
    board.fill(-1)
    sets = [0, 0, 0]
    day = 1
    recipes.clear()
    placing = -1
    moving = -1
    selected = -1
    change("room")
    save_game()

func _unhandled_input(event):
    if event.is_action_pressed("ui_cancel") and not running:
        action("back")
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        var point = get_global_transform_with_canvas().affine_inverse() * event.position
        for k in range(buttons.size() - 1, -1, -1):
            var hit = buttons[k]
            if hit[0].has_point(point):
                buttons.clear()
                action(hit[1], hit[2])
                return

func action(cmd, i = -1):
    queue_redraw()
    if name_field.has_focus():
        name_field.release_focus()
    match cmd:
        "back":
            if channel_field.visible:
                update_action("cancel_config")
                return
            if screen == "home":
                return
            var return_home = screen in ["start", "reset"] or (screen == "room" and selected < 0 and placing < 0)
            placing = -1
            selected = -1
            moving = -1
            if screen == "create":
                change("menu")
            elif return_home:
                change("home")
            else:
                change("room")
        "config", "cancel_config", "connect_repo", "refresh", "download": update_action(cmd)
        "resume": change("room")
        "home":
            selected = -1
            placing = -1
            moving = -1
            save_game()
            change("home")
        "choose": new_game(i)
        "reset": change("reset")
        "restart": change("start")
        "shop", "food", "menu":
            selected = -1
            placing = -1
            moving = -1
            change(cmd)
        "buy":
            if i in [2,3,4] and sets[i-2] > 0:
                notify("Hai già questo set")
            elif money < COST[i]:
                notify("Saldo insufficiente")
            elif i in [2,3,4]:
                money -= COST[i]
                sets[i-2] = 1
                save_game()
            else:
                placing = i
                change("room")
        "cell":
            if i == DOOR:
                notify("Lascia libero l'ingresso")
            elif placing < 0:
                selected = i if board[i] >= 0 else -1
            elif board[i] != -1:
                notify("Scegli una casella libera")
            else:
                if moving >= 0:
                    board[moving] = -1
                else:
                    money -= COST[placing]
                board[i] = placing
                placing = -1
                moving = -1
                save_game()
        "move":
            moving = selected
            placing = board[selected]
            selected = -1
        "sell":
            money += COST[board[selected]]
            board[selected] = -1
            selected = -1
            save_game()
        "stock":
            if money >= PRICE[i] * 5:
                money -= PRICE[i] * 5
                stock[i] += 5
                save_game()
            else:
                notify("Saldo insufficiente")
        "refund":
            if stock[i] > 0:
                stock[i] -= 1
                money += PRICE[i]
                save_game()
        "edit":
            if i == -1 and recipes.size() >= 6:
                notify("Menu completo: modifica uno dei 6 piatti")
                return
            editing = i
            name_field.text = "" if i < 0 else recipes[i].title
            method = 0 if i < 0 else recipes[i].method
            parts = [] if i < 0 else recipes[i].parts.duplicate()
            price = 10 if i < 0 else recipes[i].price
            change("create")
        "part":
            if i in parts:
                parts.erase(i)
            elif stock[i] > 0:
                parts.append(i)
            else:
                notify("Acquista prima questo ingrediente")
        "method":
            if i == 0 or (4+i) in board:
                method = i
            else:
                notify("Acquista e posiziona: " + METHOD[i])
        "price": price = clampi(price + i, 1, 99)
        "suggest": price = fair(parts, method)
        "remove":
            recipes.remove_at(editing)
            change("menu")
            save_game()
        "publish":
            if parts.is_empty():
                notify("Seleziona almeno un ingrediente")
                return
            var title = name_field.text.strip_edges()
            if title.is_empty():
                title = "Piatto " + str(recipes.size()+1) if editing < 0 else recipes[editing].title
            var dish = {"title":title, "parts":parts.duplicate(), "method":method, "price":price}
            if editing < 0:
                recipes.append(dish)
            else:
                recipes[editing] = dish
            change("menu")
            save_game()
        "open":
            if running:
                return
            var issue = missing()
            if issue != "":
                notify(issue)
                return
            seats = find_seats()
            running = true
            closing = false
            selected = -1
            arrival = 0.0
            speed = 1
            served = 0
            receipts = 0
            expenses = 0
        "speed": speed = 3 if speed == 1 else 1
        "close":
            closing = true
            close_reason = "Chiusura richiesta"

func center(i):
    return BOARD + Vector2(i % 9 + 0.5, floori(i / 9.0) + 0.5) * STEP

func neighbors(i):
    var result = []
    for j in [i+1,i-1,i-9,i+9]:
        if j >= 0 and j < 45 and abs(j % 9 - i % 9) <= 1:
            result.append(j)
    return result

func find_seats():
    var paths = {DOOR:[DOOR]}
    var pending = [DOOR]
    var found = []
    while not pending.is_empty():
        var cell = pending.pop_front()
        for j in neighbors(cell):
            if paths.has(j) or board[j] not in [-1,1]:
                continue
            paths[j] = paths[cell] + [j]
            if board[j] == -1:
                pending.append(j)
            else:
                for t in neighbors(j):
                    if board[t] == 0:
                        found.append({"chair":j, "table":t, "path":paths[j]})
                        break
    return found

func cost(items):
    var total = 0
    for i in items:
        total += PRICE[i]
    return total

func fair(items, technique):
    return cost(items) + 4 + items.size() + (3 if technique else 0) + (2 if STARS[cuisine] in items else 0)

func portions(r):
    var available = 99999
    for i in r.parts:
        available = mini(available, stock[i])
    return available

func issue_for(r):
    if r.method and (4+r.method) not in board:
        return "Manca: " + METHOD[r.method]
    if portions(r) < 1:
        return "Scorte esaurite"
    if r.price > fair(r.parts, r.method)+5:
        return "Prezzo troppo alto"
    return ""

func choices():
    return recipes.filter(func(r): return issue_for(r) == "")

func missing():
    if 0 not in board:
        return "Compra e posiziona un tavolo"
    if 1 not in board:
        return "Affianca una sedia al tavolo"
    if find_seats().is_empty():
        return "Serve una sedia raggiungibile accanto al tavolo"
    if not sets[0]:
        return "Compra i piatti in Arredi"
    if not sets[1] and not sets[2]:
        return "Servono posate o bacchette"
    if recipes.is_empty():
        return "Compra ingredienti e crea una ricetta" if stock.max() == 0 else "Crea un piatto in Menu"
    if choices().is_empty():
        return issue_for(recipes[0]) + " • Controlla il menu"
    return ""

func spawn():
    var free = seats.filter(func(s): return not guests.any(func(g): return g.seat.chair == s.chair))
    if free.is_empty():
        return
    var dishes = choices()
    if dishes.is_empty():
        closing = true
        close_reason = "Nessun altro piatto disponibile"
        return
    var weights = PackedFloat32Array()
    for dish in dishes:
        weights.append(clampi(6 + fair(dish.parts,dish.method) - dish.price, 1, 16))
    var rng = RandomNumberGenerator.new()
    rng.randomize()
    var order = dishes[rng.rand_weighted(weights)]
    for p in order.parts:
        stock[p] -= 1
    guests.append({"seat":free.pick_random(), "dish":order, "look":randi_range(24,31), "phase":0, "elapsed":0.0})
    arrival = 1.55

func duration(g):
    match g.phase:
        1: return 1.4 + g.dish.method * 0.55
        2: return 2.5
        _: return g.seat.path.size() * 0.27

func update_service(dt):
    arrival -= dt
    if served + guests.size() >= 10 and not closing:
        # I clienti in uscita hanno già pagato.
        var unpaid = guests.filter(func(g): return g.phase < 3).size()
        if served + unpaid >= 10:
            closing = true
            close_reason = "Turno completato"
    if not closing and arrival <= 0.0:
        spawn()
    for g in guests.duplicate():
        g.elapsed += dt
        if g.elapsed < duration(g):
            continue
        g.elapsed = 0.0
        g.phase += 1
        if g.phase == 3:
            money += g.dish.price
            receipts += g.dish.price
            expenses += cost(g.dish.parts)
            served += 1
            save_game()
        elif g.phase == 4:
            guests.erase(g)
    if closing and guests.is_empty():
        running = false
        day += 1
        change("summary")
        save_game()

func _process(delta):
    clock += delta
    if running:
        update_service(delta * speed)
        queue_redraw()
    if notice_time > 0:
        notice_time -= delta
        if notice_time <= 0:
            queue_redraw()
    if screen in ["start", "home"]:
        queue_redraw()

# Interfaccia disegnata in coordinate logiche 1280 x 720.
var boxes = {}

func panel(x, y, w, h, color, radius = 18):
    var key = [color, radius]
    if not boxes.has(key):
        var style = StyleBoxFlat.new()
        style.bg_color = color
        style.set_corner_radius_all(radius)
        boxes[key] = style
    draw_style_box(boxes[key], Rect2(x,y,w,h))

func label(value, x, y, w, size = 25, color = INK, align = HORIZONTAL_ALIGNMENT_CENTER, bold = false):
    var s = str(value)
    while size > 15 and font.get_string_size(s, align, -1, size).x > w:
        size -= 1
    var point = Vector2(x, y + (font.get_ascent(size)-font.get_descent(size))*0.5)
    draw_string(font, point, s, align, w, size, color)
    if bold:
        draw_string(font, point + Vector2(0.9,0), s, align, w, size, color)

func heading(s, x, y, w, size = 30, color = INK):
    label(s, x,y,w,size,color,HORIZONTAL_ALIGNMENT_CENTER,true)

func sprite(id, x, y, size, angle = 0.0):
    draw_set_transform(Vector2(x,y), angle)
    var source = Rect2((id % 8)*256, floori(id / 8.0)*256,256,256)
    draw_texture_rect_region(ATLAS,Rect2(-size/2.0,-size/2.0,size,size),source)
    draw_set_transform(Vector2.ZERO)

func hit(x,y,w,h,cmd,arg = -1):
    buttons.append([Rect2(x,y,w,h),cmd,arg])

func button(x,y,w,h,title,cmd,arg = -1,color = TEAL,fg = WHITE,icon = -1):
    panel(x,y+5,w,h, color.darkened(0.24),16)
    panel(x,y,w,h,color,16)
    var extra = 0
    if icon >= 0:
        sprite(icon,x+40,y+h/2.0,54)
        extra = 62
    heading(title,x+extra+8,y+h/2.0,w-extra-16,26,fg)
    hit(x,y,w,h+5,cmd,arg)

func balance():
    panel(964,15,265,62,PAPER,31)
    sprite(38,1000,46,49)
    heading(str(money) + " €",1032,45,180,34)

func header(title):
    panel(-5,-5,1290,97,TEAL,0)
    button(41,14,150,58,"Indietro","back",-1,MINT,INK)
    heading(title,210,44,725,36,WHITE)
    balance()

func _draw():
    buttons.clear()
    draw_rect(Rect2(-1600,-1600,4600,4000), Color("154d49"))
    panel(0,0,1280,720,PAPER,0)
    match screen:
        "home": draw_home()
        "start": draw_start()
        "room": draw_room()
        "shop": draw_shop()
        "food": draw_food()
        "menu": draw_menu()
        "create": draw_recipe()
        "summary": draw_summary()
        "reset":
            heading("Vuoi aprire un nuovo ristorante?",80,212,1120,44)
            label("Scegliendo una nuova cucina sostituirai la partita salvata.",80,289,1120,28)
            button(262,395,340,76,"Annulla","back")
            button(659,395,360,76,"Scegli cucina","restart",-1,CORAL)
    if notice_time > 0.0:
        panel(258,10,764,69,INK,25)
        heading(message,276,44,728,25,WHITE)

func draw_home():
    panel(0,0,1280,720,TEAL,0)
    for i in range(20):
        var tint = CORAL if i%2 == 0 else Color("ffe1b5")
        panel(i*64,0,64,33,tint,0)
        draw_circle(Vector2(i*64+32,28),32,tint,true,-1,true)
    sprite(10,82,170,106,-0.17)
    sprite(7,121,137,60,0.24)
    sprite(39,255,151,114,-0.22)
    heading("Tavola!",314,153,330,88,PAPER)
    for i in range(4):
        var shift = absf(i-1.5)*30
        var swing = sin(clock*1.65+i)*4
        sprite(i,151+i*171,316+shift+swing,185,0.18*(i-1.5))
    if cuisine >= 0:
        label("Cucina " + TYPES[cuisine] + "   •   Giorno %d   •   %d €" % [day,money],45,478,735,25,WHITE)
        button(176,516,474,68,"Continua","resume",-1,GOLD,INK)
        button(176,603,474,63,"Nuova partita","reset",-1,PAPER,INK)
    else:
        label("La tua cucina, il tuo ristorante.",48,485,725,30,PAPER)
        button(178,546,467,86,"Gioca","restart",-1,GOLD,INK)
    panel(815,122,425,535,Color("114b42"),34)
    panel(815,114,425,535,PAPER,34)
    heading("Aggiornamenti",835,171,385,35)
    panel(886,207,282,46,MINT,23)
    label("Installata: v" + VERSION,887,230,280,22,TEAL)
    if channel_field.visible:
        heading("Repository pubblico",833,295,389,24)
        label("Incolla il link di GitHub",838,331,380,20,SOFT)
        button(854,450,348,63,"Collega","connect_repo")
        button(854,531,348,57,"Annulla","cancel_config",-1,MINT,INK)
        return
    if update_status == "setup":
        sprite(37,1026,339,118,-0.15)
        heading("Collega GitHub",837,437,382,28)
        label("Puoi giocare anche offline.",836,478,384,22,SOFT)
        button(853,531,349,66,"Configura","config")
        return
    label(repository,847,295,362,21,SOFT)
    if update_status == "available":
        heading("Nuova versione!",838,364,380,31,TEAL)
        label(release_tag + "   •   " + apk_size,839,408,379,25)
        button(853,455,349,70,"Scarica APK","download",-1,GOLD,INK)
    else:
        var status_text = {
            "current": ["Sei aggiornato!", "Hai già l'ultima versione."],
            "checking": ["Controllo in corso...", "Puoi iniziare a giocare."],
            "unpublished": ["Release non trovata", "Controlla il link del progetto."],
            "invalid": ["APK non disponibile", "Verifica la release su GitHub."],
            "offline": ["Controllo non riuscito", "Riprova più tardi."]
        }[update_status]
        heading(status_text[0],837,365,381,28,TEAL)
        label(status_text[1],836,411,383,21,SOFT)
        if update_status != "checking":
            button(853,465,349,64,"Controlla ora","refresh")
    if REPOSITORY.is_empty() and update_status != "checking":
        button(853,551,349,55,"Cambia repository","config",-1,MINT,INK)

func draw_start():
    for i in range(20):
        var tint = CORAL if i%2 == 0 else Color("ffe1b5")
        panel(i*64,0,64,29,tint,0)
        draw_circle(Vector2(i*64+32,25),32,tint,true,-1,true)
    for x in [100, 1180]:
        sprite(10,x,138,92,0.44)
        sprite(7,x+56,112,54,-0.35)
    sprite(39,488,114,101,-0.24)
    heading("Tavola!",534,117,280,72,TEAL)
    label("Che cucina vuoi aprire?",110,201,1060,32)
    for i in range(4):
        var x = 43 + i * 303
        panel(x,256,285,366,Color("decdb0"),32)
        panel(x,248,285,366,TINTS[i],32)
        sprite(i,x+142,372+sin(clock*1.8+i)*4,231)
        heading(TYPES[i],x+8,520,269,36)
        panel(x+17,555,251,45,WHITE,23)
        sprite(STARS[i]+5,x+45,577,38)
        label(FOOD[STARS[i]] + "  +2 €",x+68,577,188,21,TEAL)
        hit(x,244,285,384,"choose",i)
    label("Il tuo ingrediente tipico aumenta di 2 € il prezzo consigliato.",192,665,1000,24,SOFT)
    button(26,622,160,64,"Indietro","back")

func draw_room():
    panel(0,0,1280,92,TEAL,0)
    sprite(cuisine,83,45,78)
    label("Cucina " + TYPES[cuisine],142,44,340,33,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
    label("Giorno " + str(day),485,44,182,26,WHITE)
    if running:
        panel(690,19,211,53,GOLD,26)
        heading("In chiusura" if closing else "Aperto",693,45,205,25)
    else:
        button(703,14,202,57,"Inizio","home",-1,MINT,INK)
    balance()
    panel(35,107,890,512,Color("90472e"),14)
    panel(39,103,882,509,Color("bd623e"),12)
    for i in range(45):
        var p = center(i)
        var wood = ["efb372","f5c082","ffcd90","f9c78b"][(i*7+floori(i/9.0)*2)%4]
        panel(p.x-48,p.y-48,95,95,Color(wood),2)
        for j in [-16,16]:
            draw_line(p+Vector2(-48,j),p+Vector2(47,j),Color("66321b22"),1)
        if placing >= 0 and board[i] == -1 and i != DOOR:
            panel(p.x-43,p.y-43,86,86,Color("ddfff588"),10)
            heading("+",p.x-28,p.y,56,28,TEAL)
        if i == selected or i == moving:
            panel(p.x-48,p.y-48,96,96,WHITE,11)
        if board[i] >= 0:
            var angle = 0.0
            if board[i] == 1:
                for j in neighbors(i):
                    if board[j] == 0:
                        angle = (center(j)-p).angle() + PI*0.5
                        break
            sprite(16+board[i],p.x,p.y,93,angle)
        if not running:
            hit(p.x-48,p.y-48,96,96,"cell",i)
    for x in [101,369,637]:
        panel(x,98,178,34,Color("77412d"),7)
        for j in range(3):
            panel(x+5+j*57,101,53,23,Color("ace3dd"),3)
            draw_line(Vector2(x+8+j*57,120),Vector2(x+20+j*57,104),WHITE,3)
    panel(430,543,100,78,TEAL,8)
    heading("ENTRATA",432,586,96,17,WHITE)
    heading("^",442,565,76,27,GOLD)
    panel(943,109,300,504,MINT,24)
    if running:
        draw_service()
    elif placing >= 0:
        heading("Posiziona",951,164,284,32)
        sprite(16+placing,1092,276,149)
        heading(ITEMS[placing],953,389,280,30)
        label("Tocca una casella",952,449,282,23)
        label("libera nella sala.",952,481,282,23)
        button(953,629,280,68,"Annulla","back",-1,CORAL)
        label("Il costo viene scalato solo dopo il posizionamento.",42,663,874,25)
    elif selected >= 0:
        var id = board[selected]
        sprite(id+16,1093,203,127)
        heading(ITEMS[id],951,308,284,34)
        button(962,354,261,65,"Sposta","move")
        button(962,435,261,65,"Vendi • %d €"%COST[id],"sell",-1,GOLD,INK)
        button(962,516,261,65,"Annulla","back",-1,WHITE,INK)
        toolbar()
    else:
        var ready = find_seats().size()
        heading("Prima di aprire",955,149,276,28)
        var tasks = [[0 in board,"Tavolo"], [ready>0,"Sedie utili: %d"%ready], [sets[0],"Piatti"], [sets[1] or sets[2],"Posate o bacchette"], [stock.max()>0,"Ingredienti"], [not choices().is_empty(),"Piatti in menu: %d"%choices().size()]]
        for j in range(tasks.size()):
            var y = 207 + 49*j
            draw_circle(Vector2(978,y),15,TEAL if tasks[j][0] else WHITE)
            if tasks[j][0]:
                draw_polyline(PackedVector2Array([Vector2(971,y),Vector2(977,y+6),Vector2(986,y-6)]),WHITE,4,true)
            label(tasks[j][1],1004,y,224,22,INK,HORIZONTAL_ALIGNMENT_LEFT)
        panel(955,486,276,114,WHITE,16)
        var hint = missing()
        if not hint:
            hint = "Tutto pronto! Apri la sala."
        var lines = [""]
        for word in hint.split(" "):
            if (lines[-1]+word).length() > 20:
                lines.append("")
            lines[-1] += word + " "
        for j in range(lines.size()):
            heading(lines[j],962,543+(j-(lines.size()-1)*0.5)*29,262,22,TEAL)
        toolbar()

func toolbar():
    button(37,631,246,66,"Arredi","shop",-1,TEAL,WHITE,17)
    button(299,631,339,66,"Ingredienti","food",-1,TEAL,WHITE,36)
    button(654,631,268,66,"Menu","menu",-1,TEAL,WHITE,37)
    button(943,631,300,66,"Apri la sala","open",-1,GOLD,INK)

func dish_icon(r):
    if STARS[cuisine] in r.parts:
        return cuisine
    return 32 + r.parts[0] % 4

func draw_service():
    heading("Servizio",955,147,276,30)
    label("Serviti  %d / 10" % served,953,189,280,23)
    panel(962,216,260,12,WHITE,6)
    if served > 0:
        panel(962,216,26*served,12,TEAL,6)
    heading("Incasso  %d €" % receipts,952,264,282,26,TEAL)
    var line = 0
    for g in guests:
        var route = g.seat.path
        var fraction = g.elapsed/duration(g)
        var p = center(g.seat.chair)
        var t = center(g.seat.table)
        if g.phase in [0,3]:
            var s = (fraction if g.phase == 0 else 1.0-fraction)*route.size()
            var index = mini(floori(s), route.size()-1)
            var last = center(route[index-1]) if index > 0 else center(DOOR) + Vector2(0,49)
            p = last.lerp(center(route[index]), s-index)
            p.y += sin(clock*15)*3
        if g.phase == 2:
            sprite(dish_icon(g.dish), t.x+(p.x-t.x)*0.3,t.y+(p.y-t.y)*0.3,48)
        sprite(g.look,p.x,p.y,76)
        if g.phase == 1:
            panel(p.x-26,p.y-65,52,46,WHITE,16)
            sprite(dish_icon(g.dish),p.x,p.y-42,43)
            panel(p.x-26,p.y-23,52*fraction,5,TEAL,2)
        if g.phase == 3 and fraction < 0.6:
            heading("+%d €"%g.dish.price,p.x-54,p.y-55,108,25,TEAL)
        if line < 4:
            var y = 328 + line*74
            panel(955,y-32,276,65,WHITE,16)
            sprite(g.look,989,y,54)
            label(g.dish.title,1023,y-11,197,21,INK,HORIZONTAL_ALIGNMENT_LEFT,true)
            label(["In arrivo","In cucina","A tavola","Pagato"][g.phase],1023,y+13,194,18,TEAL,HORIZONTAL_ALIGNMENT_LEFT)
            line += 1
    label("I clienti scelgono, mangiano e pagano.",45,664,593,24)
    button(650,630,252,65,"Velocità  %dx"%speed,"speed",-1,TEAL)
    if not closing:
        button(944,630,299,65,"Chiudi la sala","close",-1,CORAL)
    else:
        label("Ultimi clienti...",936,665,300,25)

func draw_shop():
    header("Arredi e attrezzature")
    for i in range(8):
        var x = 39 + 304*(i%4)
        var y = 113 + 277*floori(i/4.0)
        var bought = i in [2,3,4] and sets[i-2]
        panel(x,y+4,288,260,Color("ead9bd"),22)
        panel(x,y,288,260,WHITE,22)
        sprite(16+i,x+144,y+64,115)
        heading(ITEMS[i],x+8,y+139,272,26)
        label(NOTES[i],x+8,y+170,272,20,SOFT)
        if bought:
            heading("Acquistato",x,y+218,288,23,TEAL)
        else:
            button(x+19,y+192,250,53,"Compra • %d €"%COST[i],"buy",i,GOLD,INK)
    label("Tocca un arredo nella sala per spostarlo o rivenderlo.",38,686,1204,22,SOFT)

func draw_food():
    header("Negozio ingredienti")
    for i in range(12):
        var x = 40 + (i%4)*304
        var y = 109 + floori(i/4.0)*184
        panel(x,y+4,286,169,Color("ead9bd"))
        panel(x,y,286,169,WHITE)
        sprite(i+5,x+51,y+47,77)
        heading(FOOD[i],x+98,y+29,177,23)
        label("Scorte: %d"%stock[i],x+95,y+66,181,22,TEAL)
        button(x+10,y+97,64,56,"-1","refund",i,MINT,INK)
        button(x+84,y+97,192,56,"+5   •   %d €"%(PRICE[i]*5),"stock",i,GOLD,INK)
    label("Acquista 5 unità per volta. Usa −1 per rivendere una singola unità.",45,686,1190,22,SOFT)

func draw_menu():
    header("Il tuo menu")
    if recipes.is_empty():
        sprite(37,640,251,175,-0.14)
        heading("Il menu è ancora vuoto",70,385,1140,37)
        label("Compra gli ingredienti, combinali e decidi il prezzo.",80,446,1120,25)
    for i in range(recipes.size()):
        var r = recipes[i]
        var x = 39 + (i%2)*609
        var y = 114 + floori(i/2.0)*151
        panel(x,y,591,136,WHITE,24)
        sprite(dish_icon(r),x+71,y+68,111)
        label(r.title,x+145,y+30,308,27,INK,HORIZONTAL_ALIGNMENT_LEFT,true)
        label(METHOD[r.method]+" • %d porzioni"%portions(r),x+145,y+68,305,22,SOFT,HORIZONTAL_ALIGNMENT_LEFT)
        var issue = issue_for(r)
        label("Disponibile" if not issue else issue,x+145,y+103,305,21,TEAL if not issue else CORAL,HORIZONTAL_ALIGNMENT_LEFT,true)
        heading("%d €"%r.price,x+446,y+37,133,28)
        button(x+448,y+69,130,51,"Modifica","edit",i,MINT,INK)
        hit(x,y,590,136,"edit",i)
    button(160,594,440,77,"Compra ingredienti","food",-1,TEAL,WHITE,36)
    button(636,594,488,77,"+ Nuova ricetta","edit",-1,GOLD,INK)

func draw_recipe():
    header("Crea la tua ricetta" if editing < 0 else "Modifica ricetta")
    label("Scegli gli ingredienti • 1 unità per porzione",49,134,720,24)
    for i in range(12):
        var x = 41 + i%4*184
        var y = 166 + floori(i/4.0)*146
        panel(x,y,170,135,TEAL if i in parts else (WHITE if stock[i]>0 else Color("e9e5d9")),19)
        sprite(i+5,x+83,y+41,74)
        if i in parts:
            draw_circle(Vector2(x+148,y+21),10,GOLD)
        heading(FOOD[i],x+5,y+90,160,21,WHITE if i in parts else INK)
        label("x%d"%stock[i],x+10,y+116,150,18,MINT if i in parts else SOFT)
        hit(x,y,170,135,"part",i)
    for i in range(3):
        button(41+245*i,618,231,64,METHOD[i],"method",i,TEAL if i == method else MINT,WHITE if i == method else INK,[18,21,22][i])
    panel(789,109,436,586,MINT,24)
    sprite(dish_icon({"parts":parts}) if parts else 18,1006,262,130)
    var suggested = fair(parts,method)
    label("Costo ingredienti: %d €"%cost(parts),801,350,411,23)
    button(809,381,394,55,"Usa consigliato: %d €"%suggested,"suggest",-1,WHITE,TEAL)
    button(809,462,83,65,"−","price",-1,TEAL)
    button(1119,462,83,65,"+","price",1,TEAL)
    heading("%d €"%price,902,494,208,37)
    var hint = "Margine: %d €"%(price-cost(parts))
    if price > suggested + 5:
        hint = "Troppo caro per i clienti"
    label(hint,803,564,405,22,TEAL if price <= suggested+5 else CORAL)
    if editing >= 0:
        button(809,606,135,63,"Elimina","remove",-1,CORAL)
        button(957,606,247,63,"Salva","publish",-1,GOLD,INK)
    else:
        button(809,606,395,63,"Aggiungi al menu","publish",-1,GOLD,INK)

func draw_summary():
    panel(0,0,1280,720,TEAL,0)
    panel(279,54,722,610,PAPER,36)
    sprite(38,640,106,112)
    heading("Giorno %d • Fine servizio" % (day-1),302,199,676,39)
    label(close_reason,321,255,638,24,SOFT)
    for i in range(4):
        var y = 330+i*59
        var title = ["Clienti serviti", "Incasso", "Ingredienti usati", "Margine"][i]
        var n = [served,receipts,expenses,receipts-expenses][i]
        label(title,347,y,374,27,INK,HORIZONTAL_ALIGNMENT_LEFT,i==3)
        label(str(n) + (" €" if i else ""),721,y,204,28,TEAL,HORIZONTAL_ALIGNMENT_RIGHT,true)
    button(392,567,496,68,"Prepara il prossimo turno","back",-1,GOLD,INK)
