/// Joins [group] into one unbreakable run for line wrapping: spaces become
/// non-breaking spaces (U+00A0) and a word joiner (U+2060) follows each slash.
///
/// Use it on short groups such as "14 h ago" or "USDT/Bs 300,00" so a line
/// only wraps between groups, never inside one.
String keepTogether(String group) =>
    group.replaceAll(' ', ' ').replaceAll('/', '/⁠');
