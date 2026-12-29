const $ = (selector) => document.querySelector(selector);
const all = (selector) => Array.from(document.querySelectorAll(selector));
glyphs.apple =
  '<path fill="currentColor" stroke="none" d="M17.2 1c.1 1.5-.55 2.92-1.42 3.92-.96 1.13-2.46 1.91-3.85 1.8-.13-1.41.55-2.91 1.48-3.94C14.3 1.8 15.92 1.1 17.2 1ZM20.9 8.44a5.24 5.24 0 0 0-2.55 4.43c.02 3.33 2.94 4.4 3.06 4.45-.05.15-.47 1.62-1.55 3.14-1 1.42-2.03 2.83-3.64 2.85-1.58.03-2.09-.93-3.9-.93-1.83 0-2.4.91-3.89.96-1.54.06-2.73-1.54-3.74-2.96C2.63 17.47 1.08 12.1 3.35 8.7c1.14-1.69 2.87-2.54 4.75-2.57 1.52-.03 2.96 1.03 3.9 1.03.92 0 2.68-1.27 4.51-1.09 1.52.06 3.22.64 4.39 2.37Z"/>';
glyphs.switch =
  '<rect x="3" y="3" width="18" height="7" rx="3.5"/><rect x="3" y="14" width="18" height="7" rx="3.5"/><circle cx="7" cy="6.5" r="1"/><circle cx="17" cy="17.5" r="1"/>';
function icon(name) {
  return (
    '<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5">' +
    glyphs[name] +
    "</svg>"
  );
}
all("[data-i]").forEach((el) => {
  el.innerHTML = icon(el.dataset.i);
});
function toggleMenu(show) {
  $("#menu").setAttribute("aria-expanded", String(show));
  $("#nav").classList.toggle("open", show);
  $("#menu").innerHTML = icon(show ? "x" : "menu");
}
$("#menu").onclick = () => toggleMenu(!$("#nav").classList.contains("open"));
document.addEventListener("click", (event) => {
  if ($("#nav").classList.contains("open") && !event.target.closest("#menu"))
    toggleMenu(false);
});
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") toggleMenu(false);
});
all("[data-dialog]").forEach(
  (button) =>
    (button.onclick = () => $("#" + button.dataset.dialog).showModal()),
);
all("dialog").forEach((box) => {
  box.insertAdjacentHTML(
    "beforeend",
    '<button class="close" aria-label="Закрыть">' + icon("x") + "</button>",
  );
  box.querySelector(".close").onclick = () => box.close();
  box.onclick = (event) => {
    if (event.target === box && !box.matches(":hover")) box.close();
  };
});
$("#commit").textContent =
  "v" + release.version + " · " + release.commit.slice(0, 9);
$("#hash").textContent = release.sha;
if (release.repo) {
  $("#repo").href = release.repo;
  $("#repo").hidden = false;
}
$("#copy").onclick = async function () {
  try {
    await navigator.clipboard.writeText(release.sha);
    this.textContent = "Скопировано";
  } catch {
    window.getSelection().selectAllChildren($("#hash"));
    this.textContent = "Скопируйте выделенный текст";
  }
};
const widgets = [
  [
    "music",
    "Музыка",
    "Ставьте трек на паузу, переключайте песни и меняйте громкость. Короткое наведение открывает мини-плеер для Apple Music или Spotify.",
  ],
  [
    "folder",
    "Файлы",
    "Перетащите файл к чёлке, откройте нужное окно и заберите файл с полки. Оригинал останется на месте.",
  ],
  [
    "timer",
    "Таймеры",
    "Запускайте несколько таймеров или чередуйте 25 минут работы с короткими перерывами. Остаток времени виден прямо в чёлке.",
  ],
  [
    "clipboard",
    "Буфер обмена",
    "Ищите скопированный текст, ссылки и картинки. Сохраните нужное в избранном. Историю можно включить в настройках приватности.",
  ],
  [
    "headphones",
    "Вывод звука",
    "Переключайте звук между динамиками и наушниками. Если macOS передаёт заряд AirPods, он появится рядом с названием устройства.",
  ],
  [
    "battery-charging",
    "Аккумулятор",
    "Проверяйте уровень заряда и источник питания. Чёлка подскажет, когда Mac подключён к розетке.",
  ],
  [
    "cpu",
    "Нагрузка",
    "Следите за загрузкой процессора, памятью и свободным местом на диске. Сбор показателей останавливается при закрытии виджета.",
  ],
  [
    "calendar-days",
    "Календарь",
    "Сверяйтесь с расписанием на сегодня и переходите к ближайшей встрече в Календаре. Доступ можно дать при включении.",
  ],
  [
    "terminal",
    "Активность ИИ",
    "Следите за статусом локальных задач через события от подключённых инструментов. HALO показывает проект и время работы без чтения переписки.",
  ],
  [
    "zap",
    "Действия",
    "Открывайте Finder, Калькулятор, Терминал или Системные настройки прямо из чёлки.",
  ],
  [
    "cloud-sun",
    "Погода",
    "Запросите у Open-Meteo температуру, осадки и прогноз на пять дней для одного из девяти городов. Геолокация Mac не нужна.",
  ],
  [
    "notebook-pen",
    "Заметки",
    "Запишите мысль прямо в чёлке. Текст сохранится на этом Mac и будет доступен на других страницах HALO.",
  ],
  [
    "arrow-down-up",
    "Сеть",
    "Посмотрите скорость загрузки и отдачи. Раскройте карточку, чтобы увидеть на графике, как меняется трафик.",
  ],
  [
    "calculator",
    "Калькулятор",
    "Введите выражение со скобками, дробями и четырьмя основными действиями. Нажмите на результат, чтобы его скопировать.",
  ],
  [
    "pipette",
    "Пипетка",
    "Выберите точку на экране и скопируйте её цвет в HEX или RGB. Удобно переносить оттенки из макета в код.",
  ],
  [
    "link",
    "Быстрые ссылки",
    "Добавьте любимые сайты и приложения в чёлку. На каждой странице будут доступны те же закладки.",
  ],
  [
    "globe",
    "Мировое время",
    "Добавьте часовые пояса коллег и близких, чтобы выбрать подходящее время для звонка.",
  ],
  [
    "list-checks",
    "Напоминания",
    "Разрешите доступ к Напоминаниям Apple и просматривайте до 50 незавершённых дел прямо в панели.",
  ],
  ["bluetooth", "Bluetooth", "Проверьте подключённые устройства и заряд аксессуаров, которые передают его Mac."],
  ["wifi", "Wi-Fi", "Сравните уровень сигнала и скорость соединения с роутером."],
  ["hard-drive", "Накопитель", "Посмотрите, сколько места осталось на системном диске."],
  ["git-pull-request", "GitHub", "Укажите публичный репозиторий и обновите список запросов на слияние и запусков GitHub Actions."],
  ["coins", "Курсы валют", "Выберите пару валют и запросите последний доступный курс Frankfurter."],
  ["mic", "Диктофон", "Запишите идею. HALO сохранит аудио в папку «Музыка» на Mac."],
  ["image", "Снимки экрана", "Выберите папку со снимками и перенесите нужный файл на полку."],
  ["qr-code", "QR-код", "Превратите текст или ссылку в QR-код и скопируйте картинку."],
  ["coffee", "Кофеин", "Оставьте экран включённым на время показа презентации."],
  ["target", "Помодоро", "Запустите сессию на 25 минут и следите за числом завершённых сессий."],
  ["languages", "Перевод", "Вставьте фразу и переведите её между русским и английским с помощью системного переводчика."],
  ["gauge", "Скорость сети", "Измерьте скорость загрузки и отдачи по запросу. Тест расходует трафик."],
  ["git-branch", "Разработка", "Выберите проект, чтобы увидеть ветку и число изменений. Подключите события сборки и тестов."],
  ["download", "Загрузки", "Вставьте HTTPS-ссылку и следите за загрузкой файла в чёлке."],
];
const samples = [
  ["Afterglow", "Luna Vale", "cover"],
  ["Проект", "3 файла на полке", "folder"],
  ["24:38", "Фокус · 25 минут", "timer"],
  ["План на пятницу", "Текст · сейчас", "clipboard"],
  ["AirPods Pro", "Подключены", "headphones"],
  ["86%", "Идёт зарядка", "battery-charging"],
  ["CPU 18%", "Память 54%", "activity"],
  ["Дизайн-ревью", "Сегодня, 14:30", "calendar-days"],
  ["Сборка HALO", "В работе · 42 с", "terminal"],
  ["folder", "calculator", "terminal", "sliders-horizontal"],
  ["Москва  +8°", "Осадки 0 мм", "cloud-sun"],
  ["Идеи для сайта", "Подобрать обложку", "notebook-pen"],
  ["↓ 12,4 МБ/с", "↑ 2,1 МБ/с", "arrow-down-up"],
  ["(12 + 4) × 3", "= 48", "calculator"],
  ["#5685FF", "rgb(86, 133, 255)", "color"],
  ["apple.com", "developer.apple.com", "globe"],
  ["Токио 16:24", "Лондон 08:24", "clock"],
  ["Позвонить в студию", "Купить билеты", "list-checks"],
  ["Наушники", "Заряд 82%", "bluetooth"],
  ["866 Мбит/с", "Сигнал −53 дБм", "wifi"],
  ["148 ГБ", "Свободно из 512 ГБ", "hard-drive"],
  ["#12 · Виджеты", "Тесты пройдены", "git-pull-request"],
  ["USD → EUR", "1 USD = 0,89 EUR", "coins"],
  ["00:42", "Запись", "mic"],
  ["Снимок экрана", "Сегодня в 12:45", "image"],
  ["Ссылка", "Создать QR-код", "qr-code"],
  ["Экран включён", "Разрешить сон", "coffee"],
  ["Сегодня · 3", "За всё время · 18", "target"],
  ["Good morning", "Доброе утро", "languages"],
  ["↓ 154 Мбит/с", "↑ 78 Мбит/с", "gauge"],
  ["main", "2 изменения", "git-branch"],
  ["Макеты.zip", "Готово 68%", "download"],
];
function sample(index) {
  if (index === 9) return samples[index].map(icon).join("");
  const [a, b, type] = samples[index];
  const art =
    type === "cover"
      ? '<img src="assets/cover0.webp" alt="">'
      : type === "color"
        ? '<div class="chip"></div>'
        : icon(type);
  return art + "<span>" + a + "<small>" + b + "</small></span>";
}
function choose(index) {
  all("#list button").forEach((el, i) =>
    el.setAttribute("aria-pressed", String(i === index)),
  );
  const [symbol, name, text] = widgets[index];
  $("#detail").innerHTML =
    '<div><div class="row">' +
    icon(symbol) +
    name +
    '</div><div class="sample" aria-hidden="true">' +
    sample(index) +
    "</div></div><p>" +
    text +
    "</p>";
}
widgets.forEach(([symbol, name], index) => {
  const button = document.createElement("button");
  button.innerHTML = icon(symbol) + name;
  button.onclick = () => choose(index);
  $("#list").append(button);
});
choose(0);
const info = [
  [
    "Мини-плеер",
    "Переключите трек или сверните плеер стрелкой сверху. Демо работает без звука.",
  ],
  [
    "Рабочие пространства",
    "Собирайте страницы для работы и отдыха. Выберите карточку, чтобы узнать о ней больше.",
  ],
  [
    "Полка для файлов",
    "Переносите файлы между окнами через чёлку. Здесь показаны примеры файлов.",
  ],
  [
    "Системные показатели",
    "Загрузка процессора и памяти видна в одном месте. В демо показаны тестовые данные.",
  ],
  [
    "Компактный режим",
    "Наведите курсор на чёлку или нажмите на неё, чтобы открыть плеер.",
  ],
];
const tracks = [
  ["Afterglow", "Luna Vale", 222],
  ["Blue Hour", "North Shore", 194],
  ["Soft Focus", "Vela", 245],
];
let mode = 0,
  track = 0,
  time = 83,
  playing = false,
  interval,
  started,
  steps = [];
const timeText = (n) =>
  Math.floor(n / 60) + ":" + String(Math.floor(n % 60)).padStart(2, "0");
const bars =
  '<span class="equalizer">' +
  [9, 19, 27, 13, 22, 32, 18, 10, 19, 8]
    .map(
      (h, i) =>
        '<b style="height:' + h + "px;animation-delay:-" + i * 135 + 'ms"></b>',
    )
    .join("") +
  "</span>";
function transport(symbol, label, id) {
  return (
    '<button id="' +
    id +
    '" aria-label="' +
    label +
    '">' +
    icon(symbol) +
    "</button>"
  );
}
function progress() {
  const range = $("#progress");
  if (!range) return;
  range.value = time;
  range.style.setProperty("--progress", (time / range.max) * 100 + "%");
  $("#elapsed").textContent = timeText(time);
}
function resume() {
  clearInterval(interval);
  const el = $("#pause");
  if (!el) return;
  el.innerHTML = icon(playing ? "pause" : "play");
  el.setAttribute("aria-label", playing ? "Пауза" : "Воспроизвести без звука");
  $(".player").classList.toggle("playing", playing);
  if (!playing) return;
  started = Date.now() - time * 1000;
  interval = setInterval(() => {
    time = Math.floor((Date.now() - started) / 1000);
    if (time >= tracks[track][2]) changeTrack(1);
    else progress();
  }, 1000);
}
function changeTrack(delta) {
  const focus = document.activeElement.id;
  track = (track + delta + tracks.length) % tracks.length;
  time = 0;
  render(0);
  if (focus) document.getElementById(focus)?.focus({ preventScroll: true });
}
// Measure only at the two endpoints. The controls keep their natural size.
function reshape(index) {
  const notch = $("#notch");
  const shell = $(".shell");
  if (notch.dataset.page === String(index)) return;
  const before = shell.getBoundingClientRect();
  shell.getAnimations().forEach((animation) => animation.cancel());
  notch.dataset.page = index;
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const after = shell.getBoundingClientRect();
  shell.animate(
    [
      {
        transform:
          "scale(" +
          before.width / after.width +
          "," +
          before.height / after.height +
          ")",
      },
      { transform: "scale(1)" },
    ],
    { duration: 320, easing: "cubic-bezier(.2,.8,.2,1)" },
  );
}
function render(index, foldedByUser = false) {
  mode = index;
  if (index !== 0) playing = false;
  clearInterval(interval);
  const [title, artist, duration] = tracks[track];
  const art = '<img alt="" src="assets/cover' + track + '.webp">';
  reshape(index);
  all("[data-mode]").forEach((el, i) =>
    el.setAttribute("aria-pressed", String(index === i)),
  );
  $("#explain").innerHTML =
    "<strong>" + info[index][0] + "</strong><p>" + info[index][1] + "</p>";
  const panel = $("#panel");
  if (index === 0) {
    panel.innerHTML =
      '<div class="player"><div class="song">' +
      art +
      "<div><strong>" +
      title +
      "</strong><small>" +
      artist +
      "</small></div>" +
      bars +
      '</div><div class="timeline"><span id="elapsed"></span><input aria-label="Позиция в треке, секунд" type="range" min="0" max="' +
      duration +
      '" id="progress"><span>' +
      timeText(duration) +
      '</span></div><div class="transport">' +
      transport("rewind", "Предыдущий трек", "back") +
      transport("play", "Воспроизвести без звука", "pause") +
      transport("fast-forward", "Следующий трек", "forward") +
      "</div></div>";
    $("#back").onclick = () => changeTrack(-1);
    $("#forward").onclick = () => changeTrack(1);
    $("#pause").onclick = () => {
      playing = !playing;
      resume();
    };
    $("#progress").oninput = (e) => {
      time = Number(e.target.value);
      started = Date.now() - time * 1000;
      progress();
    };
    progress();
    resume();
  } else if (index === 1) {
    panel.innerHTML =
      '<div class="tiles">' +
      [
        [0, title],
        [5, "86%"],
        [2, "24:38"],
        [10, "Москва +8°"],
      ]
        .map(
          ([n, value]) =>
            '<button class="tile" data-card="' +
            n +
            '"><span>' +
            icon(widgets[n][0]) +
            widgets[n][1] +
            "</span><b>" +
            value +
            "</b></button>",
        )
        .join("") +
      "</div>";
    all("[data-card]").forEach(
      (card) =>
        (card.onclick = () => {
          const n = Number(card.dataset.card);
          choose(n);
          $("#widgets").scrollIntoView();
          all("#list button")[n].focus({ preventScroll: true });
        }),
    );
  } else if (index === 2) {
    panel.innerHTML =
      '<div class="files">' +
      [
        ["image", "Закат.heic"],
        ["folder", "Проект"],
        ["file-text", "План.pdf"],
      ]
        .map(
          ([symbol, name]) =>
            '<div class="file">' +
            icon(symbol) +
            "<span>" +
            name +
            "</span></div>",
        )
        .join("") +
      "</div>";
  } else if (index === 3) {
    panel.innerHTML =
      '<div class="stats">' +
      [
        ["cpu", "Процессор", 18],
        ["activity", "Память", 54],
      ]
        .map(
          ([symbol, name, n]) =>
            '<div class="stat"><span>' +
            icon(symbol) +
            name +
            "</span><b>" +
            n +
            '%</b><em style="--n:' +
            n +
            '%"></em></div>',
        )
        .join("") +
      "</div>";
  } else {
    panel.innerHTML =
      '<button class="mini" aria-label="Раскрыть мини-плеер">' +
      art +
      bars +
      "</button>";
    $(".mini").onclick = (event) => {
      select(0);
      if (event.detail === 0) $("#fold").focus({ preventScroll: true });
    };
    const mini = $(".mini");
    let hover;
    // A click on the handle leaves the cursor over the compact player.
    let waitingForExit = foldedByUser;
    mini.onmouseenter = () => {
      if (waitingForExit) return;
      hover = setTimeout(() => {
        if (mini.isConnected) select(0);
      }, 180);
    };
    mini.onmouseleave = () => {
      waitingForExit = false;
      clearTimeout(hover);
    };
  }
}
function stop() {
  steps.forEach(clearTimeout);
  steps = [];
  $("#show").innerHTML = icon("circle-play") + "Смотреть демо";
}
function select(n) {
  stop();
  render(n);
}
all("[data-mode]").forEach(
  (el) => (el.onclick = () => select(Number(el.dataset.mode))),
);
$("#prev").onclick = () => select((mode + 4) % 5);
$("#next").onclick = () => select((mode + 1) % 5);
$("#fold").onclick = (event) => {
  stop();
  render(4, event.detail !== 0);
  if (event.detail === 0) $(".mini").focus({ preventScroll: true });
};
$("#notch").addEventListener("pointerdown", stop);
$("#notch").addEventListener("keydown", stop);
$("#notch").addEventListener("focusin", () => {
  if (steps.length) stop();
});
$("#show").onclick = () => {
  if (steps.length) {
    stop();
    return;
  }
  $("#demo").scrollIntoView({ block: "center" });
  $("#show").innerHTML = icon("circle-pause") + "Остановить демо";
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) {
    select(4);
    return;
  }
  render(4);
  [0, 1, 2, 3, 0].forEach((n, i) =>
    steps.push(
      setTimeout(
        () => {
          render(n);
          if (i === 4) stop();
        },
        1600 + i * 3000,
      ),
    ),
  );
};
document.addEventListener("visibilitychange", () => {
  if (document.hidden) {
    stop();
    playing = false;
    resume();
  }
});
render(0);
