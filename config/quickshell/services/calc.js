.pragma library

// Calculator parser (pure JS: no eval, no Function, no QML objects built from text). Used by panels/PanelCalculator.qml.
//   evaluate(text, words) → { status, value, text, error }
//     status "ok"         value = number, text = rounded and formatted result ("0.3", "51", "1.21932631112635e17")
//     status "empty"      nothing typed
//     status "incomplete" unfinished account ("2+", "sqrt(", "15% d"): not an error, the panel shows nothing
//     status "error"      error = "div0" | "domain" | "overflow" | "syntax" (the panel translates it with I18n)
//   words = { sqrt: [names of the square root], of: [names of "of"] }: they come from i18n (es: raíz, de · en: sqrt, of);
//   "sqrt" and "of" are always accepted too. Accents do not matter and the letter x alone is a multiplication.
// Grammar (lowest to highest precedence):
//   expr   := term (("+" | "-") term)*
//   term   := unary (("*" | "/" | "of" | implicit) unary)*       "of": left side must be a percentage
//   unary  := ("-" | "+") unary | power
//   power  := postfix ("^" unary)?                                right-associative, -2^2 = -4
//   postfix:= primary "%"?
//   primary:= number | "(" expr ")" | fn "(" expr ")" | fn unary
// Percentages are values marked as "pct" and are resolved by the operator next to them, like pocket calculators:
//   A + B% = A + A·B/100 · A − B% = A − A·B/100 · A × B% = A·B/100 · B% alone = B/100 · X% of Y = X·Y/100
// A parenthesis that is not closed is closed by itself, so the result shows while typing.

var MAX_LENGTH = 200;
var MAX_DEPTH = 60;
var DIGITS = 15;                  // significant digits of the result (a double holds 15.9: more would show noise)
var SCI_BIG = 15;                 // from 10^15 on the result is shown in scientific notation
var SCI_SMALL = -6;               // and below 10^-6 too (0.000001 is the smallest that stays plain)

function fail(code) { throw { calc: code }; }

function fold(s) {
    return s.toLowerCase().replace(/[áàä]/g, "a").replace(/[éèë]/g, "e").replace(/[íìï]/g, "i")
            .replace(/[óòö]/g, "o").replace(/[úùü]/g, "u");
}

function wordList(list, builtin) {
    var out = [builtin];
    for (var i = 0; list && i < list.length; i++) {
        var w = fold(String(list[i] || "").trim());
        if (w && out.indexOf(w) < 0) out.push(w);
    }
    return out;
}

// text → tokens: {t:"num",v} {t:"op",v:"+-*/^"} {t:"lp"} {t:"rp"} {t:"pct"} {t:"fn"} {t:"of"}
function tokenize(src, words) {
    var sqrtWords = wordList(words && words.sqrt, "sqrt"), ofWords = wordList(words && words.of, "of");
    var all = sqrtWords.concat(ofWords);
    var s = src.replace(/,/g, "."), i = 0, tokens = [];
    while (i < s.length) {
        var c = s.charAt(i);
        if (/\s/.test(c)) { i++; continue; }
        var m;
        if ((m = /^(?:\d+\.?\d*|\.\d+)(?:e[+\-−]?\d+)?/i.exec(s.slice(i)))) {
            tokens.push({ t: "num", v: parseFloat(m[0].replace("−", "-")) });
            i += m[0].length; continue;
        }
        if (c === ".") fail("incomplete");                 // a lone point
        if (c === "+") tokens.push({ t: "op", v: "+" });
        else if (c === "-" || c === "−" || c === "–") tokens.push({ t: "op", v: "-" });
        else if (c === "*" || c === "×" || c === "·") tokens.push({ t: "op", v: "*" });
        else if (c === "/" || c === "÷") tokens.push({ t: "op", v: "/" });
        else if (c === "^") tokens.push({ t: "op", v: "^" });
        else if (c === "(") tokens.push({ t: "lp" });
        else if (c === ")") tokens.push({ t: "rp" });
        else if (c === "%") tokens.push({ t: "pct" });
        else if (c === "√") tokens.push({ t: "fn" });
        else if ((m = /^[a-zà-ÿ]+/i.exec(s.slice(i)))) {
            var w = fold(m[0]);
            if (w === "x") tokens.push({ t: "op", v: "*" });
            else if (sqrtWords.indexOf(w) >= 0) tokens.push({ t: "fn" });
            else if (ofWords.indexOf(w) >= 0) tokens.push({ t: "of" });
            else {
                // half-typed word ("sq", "d")? then it is unfinished, not wrong
                var partial = false;
                for (var k = 0; k < all.length; k++) if (all[k].indexOf(w) === 0) partial = true;
                fail(partial ? "incomplete" : "syntax");
            }
            i += m[0].length; continue;
        } else fail("syntax");
        i++;
    }
    return tokens;
}

function check(v) {
    if (isNaN(v)) fail("domain");
    if (!isFinite(v)) fail("overflow");
    return v;
}
function frac(x) { return x.pct ? x.v / 100 : x.v; }        // a percentage used as a plain number

function parse(tokens) {
    var pos = 0, depth = 0;
    function peek() { return pos < tokens.length ? tokens[pos] : null; }
    function isOp(t, v) { return t && t.t === "op" && t.v === v; }
    function enter() { if (++depth > MAX_DEPTH) fail("syntax"); }

    function expr() {
        var left = term();
        for (var t = peek(); t && t.t === "op" && (t.v === "+" || t.v === "-"); t = peek()) {
            pos++;
            var right = term(), l = frac(left), r = right.pct ? l * right.v / 100 : right.v;
            var res = t.v === "+" ? l + r : l - r;
            // 0.3 − 0.1 − 0.2 must be 0, not -2.8e-17
            if (res !== 0 && Math.abs(res) < 1e-14 * Math.max(Math.abs(l), Math.abs(r))) res = 0;
            left = { v: check(res), pct: false };
        }
        return left;
    }
    function term() {
        var left = unary();
        for (;;) {
            var t = peek();
            if (!t) break;
            if (t.t === "op" && (t.v === "*" || t.v === "/")) {
                pos++;
                var right = unary(), l = frac(left), r = frac(right);
                if (t.v === "/") { if (r === 0) fail("div0"); left = { v: check(l / r), pct: false }; }
                else left = { v: check(l * r), pct: false };
            } else if (t.t === "of") {
                pos++;
                if (!left.pct) fail("syntax");             // "of" needs a percentage on its left: 15% of 340
                left = { v: check(left.v * frac(unary()) / 100), pct: false };
            } else if (t.t === "lp" || t.t === "fn" || (t.t === "num" && tokens[pos - 1] && (tokens[pos - 1].t === "rp" || tokens[pos - 1].t === "pct"))) {
                left = { v: check(frac(left) * frac(unary())), pct: false };   // 2(3+4), 2 sqrt(9), (2)3
            } else break;
        }
        return left;
    }
    function unary() {
        var t = peek();
        if (!t) fail("incomplete");
        if (isOp(t, "-")) { pos++; enter(); var x = unary(); depth--; return { v: -x.v, pct: x.pct }; }
        if (isOp(t, "+")) { pos++; enter(); var y = unary(); depth--; return y; }
        return power();
    }
    function power() {
        var base = postfix();
        if (isOp(peek(), "^")) {
            pos++; enter();
            var e = frac(unary()), b = frac(base);
            depth--;
            if (b === 0 && e < 0) fail("div0");
            return { v: check(Math.pow(b, e)), pct: false };
        }
        return base;
    }
    function postfix() {
        var x = primary();
        while (peek() && peek().t === "pct") {
            pos++;
            if (x.pct) fail("syntax");
            x = { v: x.v, pct: true };
        }
        return x;
    }
    function primary() {
        var t = peek();
        if (!t) fail("incomplete");
        pos++;
        if (t.t === "num") return { v: check(t.v), pct: false };    // 1e400 is Infinity: overflow
        if (t.t === "lp") {
            enter();
            var x = expr();
            if (peek() && peek().t === "rp") pos++;
            else if (peek()) fail("syntax");               // else: closed by itself at the end
            depth--;
            return x;
        }
        if (t.t === "fn") {
            if (!peek()) fail("incomplete");
            enter();
            var a = peek().t === "lp" ? primary() : unary();   // sqrt(81)^2 is (sqrt 81)^2; sqrt 81 also works
            depth--;
            var v = frac(a);
            if (v < 0) fail("domain");
            return { v: Math.sqrt(v), pct: false };
        }
        fail("syntax");
    }

    var result = expr();
    if (pos < tokens.length) fail("syntax");                // a ")" with nothing open, or something left over
    return frac(result);
}

// 15 significant digits; plain from 0.000001 up to 999999999999999, scientific outside ("1.21932631112635e17", "1e-7").
// That text is what gets copied and what the account continues from; display() makes it readable for the screen.
function format(v) {
    if (v === 0) return "0";
    var r = Number(v.toPrecision(DIGITS));                      // 0.30000000000000004 → 0.3, 434.99999999999994 → 435
    if (r === 0) return "0";
    var m = /^(-?)(\d)(?:\.(\d+))?e([+-]\d+)$/.exec(r.toExponential(DIGITS - 1));
    if (!m) return String(r);
    var sign = m[1], digits = (m[2] + (m[3] || "")).replace(/0+$/, ""), e = parseInt(m[4], 10);
    if (digits === "") digits = "0";
    var out;
    if (e >= SCI_BIG || e < SCI_SMALL) {
        out = digits.charAt(0) + (digits.length > 1 ? "." + digits.slice(1) : "") + "e" + e;
    } else if (e >= 0) {
        while (digits.length < e + 1) digits += "0";
        out = digits.slice(0, e + 1) + (digits.length > e + 1 ? "." + digits.slice(e + 1) : "");
    } else {
        out = "0." + new Array(-e).join("0") + digits;
    }
    return sign + out;
}

// result text → text for the screen: the minus sign "−" and scientific notation as 1.21932631112635 × 10¹⁷
function display(text) {
    var m = /^(-?)([0-9.]+)e([+-]?)(\d+)$/.exec(text);
    if (!m) return text.replace(/-/g, "\u2212");
    var sup = "\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079";
    var exp = (m[3] === "-" ? "\u207b" : "") + m[4].replace(/\d/g, function (d) { return sup.charAt(d); });
    return (m[1] ? "\u2212" : "") + m[2] + " \u00d7 10" + exp;
}

function evaluate(src, words) {
    src = String(src === undefined || src === null ? "" : src);
    if (!/\S/.test(src)) return { status: "empty", value: 0, text: "", error: "" };
    if (src.length > MAX_LENGTH) return { status: "error", value: 0, text: "", error: "syntax" };
    try {
        var v = check(parse(tokenize(src, words)));
        return { status: "ok", value: v, text: format(v), error: "" };
    } catch (e) {
        if (e && e.calc === "incomplete") return { status: "incomplete", value: 0, text: "", error: "" };
        if (e && e.calc) return { status: "error", value: 0, text: "", error: e.calc };
        return { status: "error", value: 0, text: "", error: "syntax" };   // a bug of ours is never shown as a crash
    }
}
