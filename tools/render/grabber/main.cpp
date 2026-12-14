// Offscreen render harness for the Novrin Shield plasmoid: loads contents/ui/main.qml with stand-ins for
// what only plasmashell provides (the Plasmoid attached object and PlasmoidItem, registered here; the
// executable DataSource and i18n()), lets the mock CLI answer, then saves the window to a PNG.
// Dev only: never packaged, never run by CI. Run it through tools/render/render-shield.sh.
//
// Usage: novrin-shield-grab --qml FILE --out FILE.png [--state NAME] [--page N] [--mode window|popup]
//                        [--size WxH] [--settle MS] [--call FUNCTION]
// --state is read by the mock DataSource (stubs/org/kde/plasma/plasma5support) from the arguments.
// --mode window is plasmawindowed (Application form factor: the app with a sidebar); popup is the
// tray popup (Horizontal form factor, expanded), sized to its own height when --size gives H=0.
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QPalette>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlListProperty>
#include <QQmlProperty>
#include <QQuickItem>
#include <QQuickView>
#include <QTimer>
#include <QtQml/qqmlregistration.h>
#include <cstdio>

// --- Plasmoid (attached): one object for every item, as an applet is one per plasmoid ---------------
class PlasmoidAttached : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int formFactor READ formFactor CONSTANT)
    Q_PROPERTY(QString icon MEMBER m_icon NOTIFY iconChanged)
    Q_PROPERTY(int status MEMBER m_status NOTIFY statusChanged)
    Q_PROPERTY(QQmlListProperty<QObject> contextualActions READ contextualActions)
public:
    static PlasmoidAttached *instance()
    {
        static auto *self = new PlasmoidAttached;
        return self;
    }
    int formFactor() const { return m_formFactor; }
    void setFormFactor(int f) { m_formFactor = f; }
    QQmlListProperty<QObject> contextualActions() { return QQmlListProperty<QObject>(this, &m_actions); }
Q_SIGNALS:
    void iconChanged();
    void statusChanged();
    void contextualActionsAboutToShow();

private:
    int m_formFactor = 4;
    QString m_icon;
    int m_status = 0;
    QList<QObject *> m_actions;
};

class PlasmoidStub : public QObject
{
    Q_OBJECT
    QML_ATTACHED(PlasmoidAttached)
public:
    static PlasmoidAttached *qmlAttachedProperties(QObject *) { return PlasmoidAttached::instance(); }
};

// --- PlasmoidItem: shows its fullRepresentation, filling it (a window, or the open popup) -----------
class PlasmoidItem : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(bool expanded MEMBER m_expanded NOTIFY expandedChanged)
    Q_PROPERTY(int switchWidth MEMBER m_switchWidth NOTIFY switchWidthChanged)
    Q_PROPERTY(int switchHeight MEMBER m_switchHeight NOTIFY switchHeightChanged)
    Q_PROPERTY(QQmlComponent *preferredRepresentation MEMBER m_preferred NOTIFY preferredRepresentationChanged)
    Q_PROPERTY(QQmlComponent *compactRepresentation MEMBER m_compact NOTIFY compactRepresentationChanged)
    Q_PROPERTY(QQmlComponent *fullRepresentation MEMBER m_full NOTIFY fullRepresentationChanged)
    Q_PROPERTY(QString toolTipMainText MEMBER m_tipMain NOTIFY toolTipMainTextChanged)
    Q_PROPERTY(QString toolTipSubText MEMBER m_tipSub NOTIFY toolTipSubTextChanged)
public:
    QQuickItem *fullItem() const { return m_fullItem; }

Q_SIGNALS:
    void expandedChanged(bool expanded);
    void switchWidthChanged();
    void switchHeightChanged();
    void preferredRepresentationChanged(QQmlComponent *preferredRepresentation);
    void compactRepresentationChanged();
    void fullRepresentationChanged();
    void toolTipMainTextChanged();
    void toolTipSubTextChanged();

protected:
    void componentComplete() override
    {
        QQuickItem::componentComplete();
        if (!m_full)
            return;
        QObject *o = m_full->beginCreate(m_full->creationContext());
        m_fullItem = qobject_cast<QQuickItem *>(o);
        if (m_fullItem) {
            m_fullItem->setParent(this);
            m_fullItem->setParentItem(this);
            m_fullItem->setSize(size());
        }
        m_full->completeCreate();
        if (!m_fullItem)
            for (const QQmlError &e : m_full->errors())
                fprintf(stderr, "%s\n", qPrintable(e.toString()));
    }
    void geometryChange(const QRectF &n, const QRectF &o) override
    {
        QQuickItem::geometryChange(n, o);
        if (m_fullItem)
            m_fullItem->setSize(n.size());
    }

private:
    bool m_expanded = false;
    int m_switchWidth = 0;
    int m_switchHeight = 0;
    QQmlComponent *m_preferred = nullptr;
    QQmlComponent *m_compact = nullptr;
    QQmlComponent *m_full = nullptr;
    QString m_tipMain, m_tipSub;
    QQuickItem *m_fullItem = nullptr;
};

// --- i18n(), i18np(), i18nc(): English, %1… filled in, as KLocalizedContext does without a catalog -
class I18n : public QObject
{
    Q_OBJECT
public:
    static QString fill(QString s, const QVariantList &args)
    {
        for (int i = args.size(); i >= 1; --i)  // %10 before %1
            s.replace(QStringLiteral("%") + QString::number(i), args.at(i - 1).toString());
        return s;
    }
    Q_INVOKABLE QString i18n(const QString &s, const QVariant &a1 = {}, const QVariant &a2 = {},
                             const QVariant &a3 = {}, const QVariant &a4 = {}) const
    {
        return fill(s, {a1, a2, a3, a4});
    }
    Q_INVOKABLE QString i18nc(const QString &, const QString &s, const QVariant &a1 = {},
                              const QVariant &a2 = {}, const QVariant &a3 = {}) const
    {
        return fill(s, {a1, a2, a3});
    }
    Q_INVOKABLE QString i18np(const QString &one, const QString &many, const QVariant &n,
                              const QVariant &a2 = {}, const QVariant &a3 = {}) const
    {
        return fill(n.toInt() == 1 ? one : many, {n, a2, a3});
    }
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QCommandLineParser p;
    p.addOptions({{"qml", "main.qml", "file"}, {"out", "PNG to write", "file"},
                  {"state", "mock state (read by the mock DataSource)", "name", "idle"},
                  {"page", "FullView page (0 Overview, 1 Virus protection, 2 Firewall, 3 Encrypted DNS, 4 USB protection)", "n", "0"},
                  {"mode", "window or popup", "mode", "window"},
                  {"size", "WxH (popup: H=0 is its own height)", "size", "1120x680"},
                  {"settle", "ms to wait before the grab", "ms", "1500"},
                  {"call", "a FullView function to call once loaded (checkUp)", "name"}});
    p.process(app);
    const QStringList wh = p.value("size").split('x');
    const bool popup = p.value("mode") == "popup";
    if (!p.isSet("qml") || !p.isSet("out") || wh.size() != 2) {
        fprintf(stderr, "usage: %s --qml main.qml --out file.png [--state S] [--page N] [--mode M] [--size WxH]\n", argv[0]);
        return 2;
    }

    if (QIcon::themeName().isEmpty() || QIcon::themeName() == "hicolor")
        QIcon::setThemeName(qEnvironmentVariable("RENDER_ICON_THEME", "breeze"));

    // PlasmaCore.Types.FormFactor: Horizontal 2 (a panel's tray), Application 4 (plasmawindowed).
    PlasmoidAttached::instance()->setFormFactor(popup ? 2 : 4);
    const char *uri = "org.kde.plasma.plasmoid";
    qmlRegisterType<PlasmoidItem>(uri, 2, 0, "PlasmoidItem");
    qmlRegisterUncreatableType<PlasmoidStub>(uri, 2, 0, "Plasmoid", "Plasmoid is an attached object");

    QQuickView view;
    I18n i18n;
    view.rootContext()->setContextObject(&i18n);
    view.setResizeMode(QQuickView::SizeRootObjectToView);
    view.resize(wh[0].toInt(), wh[1].toInt() > 0 ? wh[1].toInt() : 600);
    view.setSource(QUrl::fromLocalFile(p.value("qml")));
    if (view.status() != QQuickView::Ready) {
        for (const QQmlError &e : view.errors())
            fprintf(stderr, "%s\n", qPrintable(e.toString()));
        return 1;
    }
    auto *root = qobject_cast<PlasmoidItem *>(view.rootObject());
    if (!root || !root->fullItem()) {
        fprintf(stderr, "main.qml did not make a PlasmoidItem with a fullRepresentation\n");
        return 1;
    }
    root->fullItem()->setProperty("page", p.value("page").toInt());
    if (p.isSet("call"))  // e.g. checkUp: start the check-up, as the Check button does
        QMetaObject::invokeMethod(root->fullItem(), qPrintable(p.value("call")));
    if (popup) {
        root->setProperty("expanded", true);  // the popup opening: refreshAll()
        // Under the popup, the colour scheme's window background (no Plasma dialog frame or blur).
        view.setColor(QGuiApplication::palette().color(QPalette::Window));
    }
    view.show();

    const int settle = p.value("settle").toInt();
    QTimer::singleShot(settle, &app, [&] {
        if (popup && wh[1].toInt() == 0) {
            // The popup's height is main.qml's Layout.preferredHeight for it.
            const QQmlProperty h(root->fullItem(), "Layout.preferredHeight", qmlContext(root->fullItem()));
            view.resize(view.width(), qRound(h.read().toReal()));
        }
        QTimer::singleShot(popup ? 400 : 0, &app, [&] {
            const QImage img = view.grabWindow();
            if (img.isNull() || !img.save(p.value("out"))) {
                fprintf(stderr, "could not grab or save %s\n", qPrintable(p.value("out")));
                app.exit(1);
                return;
            }
            app.exit(0);
        });
    });
    return app.exec();
}

#include "main.moc"
