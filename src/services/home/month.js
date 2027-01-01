.pragma library

// Six weeks of a month (0 to 11) from Sunday, with the days before and after it
// (cur false). For the classic Calendar card and the new top bar's.
function days(year, month) {
    var firstDow   = new Date(year, month, 1).getDay()
    var daysInMon  = new Date(year, month + 1, 0).getDate()
    var daysInPrev = new Date(year, month, 0).getDate()
    var days = []
    for (var p = firstDow - 1; p >= 0; p--)
        days.push({ n: daysInPrev - p, cur: false })
    for (var d = 1; d <= daysInMon; d++)
        days.push({ n: d, cur: true })
    var tail = 42 - days.length
    for (var t = 1; t <= tail; t++)
        days.push({ n: t, cur: false })
    return days
}
