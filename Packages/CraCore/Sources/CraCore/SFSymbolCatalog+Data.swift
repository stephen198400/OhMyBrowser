// Curated lightweight SF Symbol catalog (~60 common symbols for Space & Folder icons).

extension SFSymbolCatalog {
    static let releaseData: [String: (macOS: String, iOS: String)] = [
        "2019": ("10.15", "13.0"),
        "2020": ("11.0", "14.0"),
        "2021": ("12.0", "15.0"),
        "2022": ("13.0", "16.0"),
        "2023": ("14.0", "17.0"),
    ]

    static let categoryData: [(String, String, String)] = [
        ("objectsandtools", "Objects & Tools", "folder"),
        ("communication", "Communication", "message"),
        ("devices", "Devices", "desktopcomputer"),
        ("nature", "Nature", "leaf"),
        ("commerce", "Commerce", "cart"),
    ]

    static let rowData = """
    folder|2019|objectsandtools|folder directory|
    folder.fill|2019|objectsandtools|folder directory|
    house|2019|objectsandtools|home house|
    house.fill|2019|objectsandtools|home house|
    star|2019|objectsandtools|star favorite|
    star.fill|2019|objectsandtools|star favorite|
    heart|2019|objectsandtools|heart love favorite|
    heart.fill|2019|objectsandtools|heart love favorite|
    bookmark|2019|objectsandtools|bookmark save|
    bookmark.fill|2019|objectsandtools|bookmark save|
    book|2019|objectsandtools|book read study|
    book.fill|2019|objectsandtools|book read study|
    doc|2019|objectsandtools|document file page|
    doc.text|2019|objectsandtools|document text note|
    tray|2019|objectsandtools|inbox tray|
    archivebox|2019|objectsandtools|archive box|
    briefcase|2019|objectsandtools|work job office|
    briefcase.fill|2019|objectsandtools|work job office|
    hammer|2019|objectsandtools|tools build dev|
    wrench|2019|objectsandtools|tools settings fix|
    gearshape|2020|objectsandtools|settings gear config|
    tag|2019|objectsandtools|tag label|
    pin|2019|objectsandtools|pin|
    paperclip|2019|objectsandtools|attachment clip|
    link|2019|objectsandtools|link url web|
    magnifyingglass|2019|objectsandtools|search find|
    lightbulb|2019|objectsandtools|idea tip|
    flag|2019|objectsandtools|flag mark|
    calendar|2019|objectsandtools|calendar schedule date|
    clock|2019|objectsandtools|time clock|
    lock|2019|objectsandtools|lock security private|
    key|2020|objectsandtools|key password auth|
    sparkles|2019|objectsandtools|sparkle ai magic|
    paintbrush|2019|objectsandtools|design art paint|
    music.note|2019|objectsandtools|music audio|
    film|2019|objectsandtools|video movie media|
    gamecontroller|2019|objectsandtools|game play|
    message|2019|communication|chat message|
    envelope|2019|communication|mail email|
    bell|2019|communication|notification alert|
    bubble.left|2019|communication|comment chat|
    person|2019|communication|person user profile|
    person.2|2019|communication|people team group|
    globe|2019|communication|web internet world|
    desktopcomputer|2019|devices|mac computer desktop|
    laptopcomputer|2020|devices|laptop macbook|
    iphone|2020|devices|phone mobile|
    terminal|2020|devices|code terminal cli shell|
    chevron.left.forwardslash.chevron.right|2019|devices|code dev programming|
    cpu|2020|devices|chip hardware system|
    server.rack|2020|devices|server cloud infra|
    externaldrive|2020|devices|disk drive storage|
    sun.max|2019|nature|sun light day|
    moon|2019|nature|moon dark night|
    cloud|2019|nature|cloud sync|
    flame|2019|nature|fire hot|
    bolt|2019|nature|fast lightning power|
    leaf|2020|nature|nature green plant|
    cart|2019|commerce|shop buy store|
    creditcard|2019|commerce|finance pay money|
    chart.bar|2019|commerce|analytics stats data|
    airplane|2019|commerce|travel flight trip|
    """
}
