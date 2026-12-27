# Camera Cut Editor — Quick start

[日本語](#日本語) · [English](#english) · [简体中文](#简体中文) · [Português (Brasil)](#português-brasil) · [Español](#español) · [Русский](#русский)

## 日本語

**起動:** Godot 4.8、Python 3.10以上を用意します。検証済みデータの出力にはLean 4.19が必要です。新しく展開したフォルダで次を実行してください。

```sh
python3 tools/doctor.py
python3 tools/setup.py --sample
```

Godotで `runtime/project.godot` をインポートして実行し、上部ツールバーの言語選択から表示言語を選べます。

**ゲーム内カメラ**

1. 「ゲーム内領域」→「画角を登録」。地図で焦点をクリック（視線を指定するならドラッグ）、候補を選び「画角登録して領域へ」。
2. 登録した画角を選び、「矩形」で地図上をドラッグ。条件は「内側」にします。
3. 「固定／追従」で領域を選びます。「固定」か「追従」を指定し、追従なら領域内の基準点をクリック。視線を選んで「設定」。「試す」で仮人物を動かし、構図を確認します。
4. 各編集データを保存。「ゲーム内カメラ出力」で検証済みデータを別フォルダーへ書き出します。元ゲームへの自動適用は行われません。実ゲームへ接続するには対応するアダプタが必要です。

**映像演出:** 「画角動線」では地図で焦点を設定し、候補から画角を採用してカット順・尺を調整できます。動線が必要なら「動線」で描画・適用し、再生で確認します。

詳細: [日本語README](README.ja.md) · [付属サンプル](examples/portable-demo/README.ja.md)

## English

**Start:** Install Godot 4.8 and Python 3.10 or later. Verified export also requires Lean 4.19. In a newly extracted folder, run:

```sh
python3 tools/doctor.py
python3 tools/setup.py --sample
```

Import and run `runtime/project.godot` in Godot. Choose the display language in the top toolbar.

**Gameplay cameras**

1. Open Gameplay regions, then Register shot. Click the map to set focus (drag to set direction), choose a candidate, and register it to return to regions.
2. Select the registered shot, choose Rectangle, and drag on the map. Set the condition to Inside.
3. In Fixed / Follow, select the region. Choose Fixed or Follow; for Follow, click a reference point inside the region. Choose gaze, apply the setting, then use Test to move the stand-in and inspect the framing.
4. Save your editing data. Export gameplay cameras creates a verified bundle in a separate folder; it does not apply it to the original game. Integration requires a compatible adapter.

**Cinematics:** In Camera paths, set a focus on the map, adopt a candidate shot, and adjust cut order and duration. For motion, draw and apply a path, then play it back.

More: [English README](README.md) · [Included sample](examples/portable-demo/README.ja.md)

## 简体中文

**启动：** 安装 Godot 4.8 和 Python 3.10 或以上版本。导出经过验证的数据还需要 Lean 4.19。在新解压的目录中运行：

```sh
python3 tools/doctor.py
python3 tools/setup.py --sample
```

在 Godot 中导入并运行 `runtime/project.godot`。通过顶部工具栏的语言选项切换显示语言。

**游戏摄像机**

1. 打开游戏区域，选择登记镜头。点击地图设置焦点（拖动设置朝向），选择候选镜头，登记后返回区域。
2. 选择已登记镜头，使用矩形工具在地图上拖动。将触发条件设为内部。
3. 在固定／跟随模式下选择区域。指定固定或跟随；跟随时点击区域内的基准点。选择视线目标并应用，再通过试用移动测试角色、检查构图。
4. 保存编辑数据。导出游戏摄像机将在独立目录生成经过验证的数据，不会自动修改原游戏。接入游戏需要兼容的适配器。

**演出镜头：** 在镜头路径模式中设置地图焦点，采用候选镜头，调整顺序和时长。如需镜头移动，可绘制并应用路径，然后播放检查。

更多：[英文 README](README.md) · [附带示例](examples/portable-demo/README.ja.md)

## Português (Brasil)

**Início:** Instale Godot 4.8 e Python 3.10 ou superior. A exportação verificada também exige Lean 4.19. Em uma pasta recém-extraída, execute:

```sh
python3 tools/doctor.py
python3 tools/setup.py --sample
```

Importe e execute `runtime/project.godot` no Godot. Escolha o idioma na barra de ferramentas superior.

**Câmeras de jogo**

1. Abra Regiões de jogo e escolha Registrar corte. Clique no mapa para definir o foco (arraste para definir a direção), selecione uma opção e registre o corte para voltar às regiões.
2. Selecione o corte registrado, escolha Retângulo e arraste no mapa. Defina a condição como Dentro.
3. Em Fixa / Seguir, selecione a região. Escolha câmera Fixa ou Seguir; neste último caso, clique em um ponto de referência dentro da região. Escolha para onde a câmera olha, aplique e use Testar para mover o personagem de teste e conferir o enquadramento.
4. Salve os dados de edição. Exportar câmeras de jogo cria um pacote verificado em uma pasta separada, sem aplicá-lo automaticamente ao jogo original. É necessário um adaptador compatível para integrar o jogo.

**Cenas cinematográficas:** Em Trajetórias de câmera, defina o foco no mapa, use um corte e ajuste a ordem e duração. Para criar movimento, desenhe e aplique a trajetória e confira a reprodução.

Mais: [README em inglês](README.md) · [Exemplo incluído](examples/portable-demo/README.ja.md)

## Español

**Inicio:** Instala Godot 4.8 y Python 3.10 o posterior. La exportación verificada requiere también Lean 4.19. En una carpeta recién extraída, ejecuta:

```sh
python3 tools/doctor.py
python3 tools/setup.py --sample
```

Importa y ejecuta `runtime/project.godot` en Godot. Selecciona el idioma en la barra de herramientas superior.

**Cámaras de juego**

1. Abre Zonas de juego y elige Registrar corte. Haz clic en el mapa para definir el enfoque (arrastra para orientar), selecciona una opción y registra el corte para volver a las regiones.
2. Selecciona el corte registrado, elige Rectángulo y arrastra en el mapa. Establece la condición Dentro.
3. En Fija / Seguir, selecciona la región. Elige cámara fija o seguimiento; para el seguimiento, haz clic en un punto de referencia dentro de la región. Elige hacia dónde mira la cámara, aplica el ajuste y usa Probar para mover el personaje de prueba y comprobar el encuadre.
4. Guarda los datos de edición. Exportar cámaras de juego crea un paquete verificado en una carpeta aparte y no lo aplica automáticamente al juego original. La integración requiere un adaptador compatible.

**Escenas cinematográficas:** En Trayectorias, define el enfoque en el mapa, usa un corte y ajusta su orden y duración. Para añadir movimiento, dibuja y aplica la trayectoria y comprueba la reproducción.

Más: [README en inglés](README.md) · [Ejemplo incluido](examples/portable-demo/README.ja.md)

## Русский

**Запуск:** Установите Godot 4.8 и Python 3.10 или новее. Для проверенного экспорта также требуется Lean 4.19. В новой распакованной папке выполните:

```sh
python3 tools/doctor.py
python3 tools/setup.py --sample
```

Импортируйте и запустите `runtime/project.godot` в Godot. Выберите язык на верхней панели инструментов.

**Игровые камеры**

1. Откройте Зоны игры и выберите регистрацию кадра. Щёлкните по карте, чтобы задать фокус (перетащите для направления), выберите вариант и зарегистрируйте кадр для возврата к зонам.
2. Выберите зарегистрированный кадр и инструмент Прямоугольник, затем перетащите по карте. Укажите условие Внутри.
3. В разделе Фиксация / Слежение выберите зону. Выберите фиксированную камеру или слежение; для слежения укажите опорную точку внутри зоны. Задайте направление взгляда, примените настройку и включите тест, чтобы перемещать тестового персонажа и проверять композицию.
4. Сохраните данные редактирования. Экспорт игровых камер создаёт проверенный пакет в отдельной папке, не изменяя исходную игру автоматически. Для интеграции необходим совместимый адаптер.

**Кинематографические сцены:** В разделе Траектории задайте фокус на карте, примите вариант кадра и настройте порядок и длительность. Для движения нарисуйте и примените траекторию, затем проверьте воспроизведение.

Подробнее: [README на английском](README.md) · [Пример](examples/portable-demo/README.ja.md)
