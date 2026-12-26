"""Các bài thử trên máy thật: (tên, kiểu gõ, phím, chữ cuối cùng, ms giữa hai phím[, chữ có sẵn, con trỏ lùi mấy chữ])."""
DOCS = [
    ("first", "vni", "d9a38ng ca61p ", "đẳng cấp ", 110),
    ("late-tone", "vni", "xin chao2 tieng61 viet65 ", "xin chào tiếng việt ", 100),
    ("fast", "vni", "d9a38ng ca61p tuye65t d9o61i ", "đẳng cấp tuyệt đối ", 45),
    ("last-tone", "vni", "xin cu5", "xin cụ", 110),
    ("capital", "vni", "D9", "Đ", 110),
    ("typo", "vni", "tie61nj{BS}g ", "tiếng ", 100),
    ("backspace", "vni", "tie61ng{BS}{BS}{BS}e65t ", "tiệt ", 90),
    ("left", "vni", "lo71n {LEFT}2", "lờn ", 120),
    ("enter", "vni", "xin cha2o{RET}d9i ho5c ", "xin chào\u23ceđi học ", 110),
    ("telex", "telex", "ddawngr caaps tuyeetj ", "đẳng cấp tuyệt ", 100),
    ("telex-w", "telex", "w tuw uwowcs ", "ư tư ước ", 110),
    ("telex-english", "telex", "xin user class ok ", "xin user class ok ", 100),
    ("middle", "vni", " d9e6m", "trời đêm mưa", 110, "trời mưa", 4),
]
TESTS = {"gdocs": DOCS}
