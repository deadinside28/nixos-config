// Поверхность панели: скруглённая, с мягкой тенью M3.
// Поддерживает attachEdge ("left" | "right" | "top" | "bottom" | ""):
// когда панель примыкает к панели задач или рамке экрана, примыкающая
// сторона становится плоской, а по её краям рисуются вогнутые скругления
// («филлеты», как в Caelestia), чтобы меню плавно перетекало в панель/рамку.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property color color: Theme.surfaceContainer
    property real radius: Theme.radius.xl
    property bool shadow: true
    // К какому краю панели/рамки примыкает карточка: "" | "left" | "right" | "top" | "bottom"
    property string attachEdge: ""
    property real filletRadius: 20
    property real topLeftRadius: attachEdge === "left" || attachEdge === "top" ? 0 : radius
    property real topRightRadius: attachEdge === "right" || attachEdge === "top" ? 0 : radius
    property real bottomLeftRadius: attachEdge === "left" || attachEdge === "bottom" ? 0 : radius
    property real bottomRightRadius: attachEdge === "right" || attachEdge === "bottom" ? 0 : radius
    default property alias content: inner.data

    // клики внутри карточки не должны закрывать оверлей
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: event => event.accepted = true
    }

    RectangularShadow {
        anchors.fill: bg
        visible: root.shadow
        radius: bg.radius
        blur: 24
        spread: 0
        offset.y: 6
        // под стеклянной карточкой тень просвечивает — делаем её легче
        color: Theme.alpha(Theme.shadow, (Theme.dark ? 0.5 : 0.22) * (root.color.a < 0.99 ? 0.4 : 1))
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        color: root.color
    }

    // Вогнутые уголки («ушки» / fillets), благодаря которым карточка
    // визуально вырастает прямо из панели задач или рамки экрана.
    // Рисуем через Canvas (квадрат r×r минус круг радиуса r с центром в углу):
    // без артефактов GPU-триангуляции Shape.CurveRenderer и строго в рамках r×r.
    readonly property real fr: attachEdge !== "" ? filletRadius : 0

    // 1. Первый вогнутый уголок (сверху для left/right, слева для top/bottom)
    Canvas {
        id: filletA
        readonly property real cutX: root.attachEdge === "left" ? root.fr : 0
        readonly property real cutY: root.attachEdge === "top" ? root.fr : 0
        readonly property color fillColor: root.color
        x: root.attachEdge === "left" ? 0 : root.attachEdge === "right" ? root.width - root.fr : -root.fr
        y: root.attachEdge === "top" ? 0 : root.attachEdge === "bottom" ? root.height - root.fr : -root.fr
        width: root.fr
        height: root.fr
        visible: root.fr > 0
        onFillColorChanged: requestPaint()
        onCutXChanged: requestPaint()
        onCutYChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const r = width;
            ctx.reset();
            if (r <= 0)
                return;
            ctx.globalCompositeOperation = "source-over";
            ctx.fillStyle = fillColor;
            ctx.fillRect(0, 0, r, r);
            ctx.globalCompositeOperation = "destination-out";
            ctx.fillStyle = "#ffffff";
            ctx.beginPath();
            ctx.arc(cutX, cutY, r, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    // 2. Второй вогнутый уголок (снизу для left/right, справа для top/bottom)
    Canvas {
        id: filletB
        readonly property real cutX: root.attachEdge === "right" ? 0 : root.fr
        readonly property real cutY: root.attachEdge === "bottom" ? 0 : root.fr
        readonly property color fillColor: root.color
        x: root.attachEdge === "left" ? 0 : root.attachEdge === "right" ? root.width - root.fr : root.width
        y: root.attachEdge === "top" ? 0 : root.attachEdge === "bottom" ? root.height - root.fr : root.height
        width: root.fr
        height: root.fr
        visible: root.fr > 0
        onFillColorChanged: requestPaint()
        onCutXChanged: requestPaint()
        onCutYChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const r = width;
            ctx.reset();
            if (r <= 0)
                return;
            ctx.globalCompositeOperation = "source-over";
            ctx.fillStyle = fillColor;
            ctx.fillRect(0, 0, r, r);
            ctx.globalCompositeOperation = "destination-out";
            ctx.fillStyle = "#ffffff";
            ctx.beginPath();
            ctx.arc(cutX, cutY, r, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    Item {
        id: inner
        anchors.fill: parent
        clip: true
    }
}
