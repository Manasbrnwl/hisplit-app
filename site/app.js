/* The reader on the hero is the app's own parser, ported from
   lib/sms/sms_parser.dart and lib/sms/balance_parser.dart. It runs in the
   page and sends nothing anywhere, which is the same promise the app makes. */

(function () {
  "use strict";

  document.documentElement.classList.remove("no-js");

  /* ---------- money ---------- */

  var inr = new Intl.NumberFormat("en-IN");

  function formatInr(paise) {
    var rupees = Math.abs(paise) / 100;
    var body =
      rupees === Math.round(rupees)
        ? inr.format(Math.round(rupees))
        : inr.format(Math.floor(rupees)) +
          "." +
          String(Math.round((rupees - Math.floor(rupees)) * 100)).padStart(2, "0"); // taste-skill-ignore: paise on a price
    return "\u20B9" + body;
  }

  /* ---------- the parser ---------- */

  var OTP = /\b(otp|one[- ]time password|verification code)\b/i;
  var COMPLETED = /\b(debited|credited|spent|sent rs|received rs)\b/i;
  var PROMO = /pre-?approved|\boffer\b|apply now|\beligible\b|loan of|limited period|click here|\bunlock\b|\bdeals?\b/i;
  var REQUEST = /has requested|collect request|is due on|due date|will be (?:debited|deducted)|\bpremium due\b|auto-?pay (?:is )?scheduled/i;
  var FAILED = /\b(failed|declined|unsuccessful|reversed)\b/i;
  var NOT_MONEY = /\b(?:bonus|reward|loyalty)\s+points?\b/i;

  var AMOUNT = /(?:rs\.?|inr|\u20B9)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)/gi;
  var AMOUNT_BY = /(?:debited|credited)\s+by\s+(?:rs\.?|inr|\u20B9)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)/gi;
  var BALANCE_CONTEXT = /(bal|balance|limit|avl|available)[^0-9]{0,12}$/i;

  var DEBIT = /\b(debited|spent|sent|paid|withdrawn|purchase|debit|transferred from|txn of)\b/i;
  var CREDIT = /\b(credited|received|deposited|refund(?:ed)?|added)\b/i;

  var ACCOUNT = /(?:a\/c|\bac\b|acct|account|card)(?:\s*(?:no\.?|number))?(?:\s*ending(?:\s*with)?)?\s*[:\-]?\s*[x*.]*\s*(\d{3,6})\b/i;
  var SELF = /own (?:a\/c|acct|account)|self[- ]transfer|\bto self\b|\bto\s+(?:your\s+)?(?:a\/c|acct|account)\s*(?:no\.?)?\s*[x*.]*\s*\d{3,6}/i;
  var CARD_BILL = /\bcred\b|cred club|credit ?card bill|\bcc (?:bill|payment)/i;

  var NAME = "[a-z0-9][a-z0-9 &.'*_@\\-]{1,40}?";
  var END =
    "\\s*(?=\\bon\\b|\\bref|\\brrn\\b|\\bupi\\b|\\bvia\\b|\\bthru\\b|\\bavl\\b|\\bif\\b|\\bnot\\b|\\.\\s|\\.$|\\n|;|,|$)";
  var PAYEES = [
    new RegExp("\\b(?:trf\\s+)?to\\s+(?:vpa\\s+)?(?!your\\b|own\\b|a\\/c|acct|account|dispute\\b)(" + NAME + ")" + END, "i"),
    new RegExp("\\bat\\s+(" + NAME + ")" + END, "i"),
    new RegExp(";\\s*(" + NAME + ")\\s+credited", "i"),
    new RegExp("\\bfrom\\s+(?:vpa\\s+)?(?!your\\b|a\\/c|acct|account)(" + NAME + ")" + END, "i")
  ];

  var BANKS = [
    ["HDFC", "HDFC"], ["ICICI", "ICICI"], ["SBIC", "SBI"], ["SBI", "SBI"], ["AXIS", "Axis"],
    ["KOTAK", "Kotak"], ["YESB", "Yes Bank"], ["IDFC", "IDFC First"], ["PNB", "PNB"],
    ["INDUS", "IndusInd"], ["FED", "Federal"], ["CSB", "CSB"], ["BOB", "Bank of Baroda"], ["PAYTM", "Paytm"]
  ];

  var CATEGORIES = {
    food: ["swiggy", "zomato", "dining", "restaurant", "cafe", "chai", "starbucks", "dominos", "pizza",
      "mcdonald", "kfc", "burger", "bakery", "haldiram", "biryani", "dhaba", "barbeque", "grill", "kitchen", "chaayos"],
    groceries: ["blinkit", "zepto", "bigbasket", "instamart", "dmart", "jiomart", "kirana", "supermarket"],
    shopping: ["amazon", "flipkart", "myntra", "ajio", "nykaa", "meesho", "tata cliq", "decathlon", "ikea", "croma"],
    travel: ["metro", "uber", "ola", "rapido", "irctc", "indigo", "air india", "vistara", "makemytrip", "goibibo",
      "redbus", "fuel", "petrol", "hpcl", "bpcl", "indian oil", "fastag", "parking", "hotel", "oyo",
      "fillingstatio", "filling station", "petrol pump", "petroleum"],
    bills: ["electricity", "bescom", "tata power", "adani", "jio", "airtel", "vodafone", "bsnl", "recharge",
      "broadband", "gas", "water", "insurance", "lic", "rent"],
    entertainment: ["netflix", "spotify", "hotstar", "prime video", "bookmyshow", "pvr", "inox", "steam"],
    health: ["pharmacy", "apollo", "medplus", "1mg", "pharmeasy", "netmeds", "hospital ", "clinic", "diagnostic"]
  };

  var LABELS = {
    food: "Food & dining", groceries: "Groceries", shopping: "Shopping", travel: "Travel",
    bills: "Bills & recharge", entertainment: "Entertainment", health: "Health",
    people: "People", other: "Other"
  };

  var MARKS = {
    food: "FD", groceries: "GR", shopping: "SH", travel: "TR", bills: "BL",
    entertainment: "EN", health: "HE", people: "PP", other: "OT"
  };

  function titleCase(s) {
    return s
      .trim()
      .toLowerCase()
      .replace(/\b[a-z]/g, function (c) {
        return c.toUpperCase();
      });
  }

  function findAmount(text) {
    var hits = [];
    var m;
    AMOUNT_BY.lastIndex = 0;
    while ((m = AMOUNT_BY.exec(text))) hits.push({ i: m.index, v: m[1] });
    AMOUNT.lastIndex = 0;
    while ((m = AMOUNT.exec(text))) hits.push({ i: m.index, v: m[1] });
    hits.sort(function (a, b) {
      return a.i - b.i;
    });
    for (var k = 0; k < hits.length; k++) {
      var before = text.slice(Math.max(0, hits[k].i - 20), hits[k].i);
      if (BALANCE_CONTEXT.test(before)) continue; // that figure is a balance
      var value = parseFloat(hits[k].v.replace(/,/g, ""));
      if (!isNaN(value)) return Math.round(value * 100);
    }
    return null;
  }

  /* The mirror of the guard above: read exactly what the parser throws away. */
  var BAL_LABEL = /\b(?:(?:avl|aval|available|a\/c|ac|acct|account|closing|updated|net|total)\.?\s*)?bal(?:ance)?\b/gi;
  var BAL_GAP = /^[\s:\-=]*(?:is|of|now)?[\s:\-]*(?:rs\.?|inr|\u20B9)?\s*/i;
  var BAL_FIG = /^([0-9][0-9,]*(?:\.[0-9]{1,2})?)/;

  function readBalance(text) {
    var m;
    BAL_LABEL.lastIndex = 0;
    while ((m = BAL_LABEL.exec(text))) {
      var after = text.slice(m.index + m[0].length, m.index + m[0].length + 28);
      var gap = after.match(BAL_GAP);
      if (!gap) continue;
      var fig = after.slice(gap[0].length).match(BAL_FIG);
      if (!fig) continue;
      var value = parseFloat(fig[1].replace(/,/g, ""));
      if (!isNaN(value)) return Math.round(value * 100);
    }
    return null;
  }

  function categorise(payee) {
    var p = " " + payee.toLowerCase() + " ";
    for (var key in CATEGORIES) {
      for (var i = 0; i < CATEGORIES[key].length; i++) {
        if (p.indexOf(CATEGORIES[key][i]) !== -1) return key;
      }
    }
    return "other";
  }

  function bankFrom(sender, text) {
    var hay = (sender + " " + text).toUpperCase();
    for (var i = 0; i < BANKS.length; i++) {
      if (hay.indexOf(BANKS[i][0]) !== -1) return BANKS[i][1];
    }
    return null;
  }

  function parse(sender, body) {
    if (!body || !body.trim()) return { skip: "Nothing to read yet." };
    if (/^\+?\d{6,}$/.test(sender.trim())) return { skip: "Personal texts are skipped. Only bank sender IDs are read." };
    if (OTP.test(body) && !COMPLETED.test(body)) return { skip: "This is an OTP. Hisplit never stores it." };
    if (PROMO.test(body)) return { skip: "This is an offer, not a payment. Skipped." };
    if (REQUEST.test(body)) return { skip: "This is a request or a reminder, not a completed payment." };
    if (FAILED.test(body)) return { skip: "This payment did not go through. Skipped." };
    if (NOT_MONEY.test(body)) return { skip: "Reward points are not money. Skipped." };

    var amount = findAmount(body);
    if (amount === null) return { skip: "No amount found, so there is nothing to record." };

    var d = body.search(DEBIT);
    var c = body.search(CREDIT);
    if (d < 0 && c < 0) return { skip: "No payment verb here, so this is not a transaction." };
    var isDebit = c < 0 ? true : d < 0 ? false : d < c;

    var payee = null;
    for (var i = 0; i < PAYEES.length; i++) {
      var hit = body.match(PAYEES[i]);
      if (hit && hit[1] && hit[1].trim().length > 1) {
        payee = titleCase(hit[1]);
        break;
      }
    }
    if (!payee) payee = isDebit ? "Payment" : "Money in";

    var acct = body.match(ACCOUNT);
    var selfTransfer = SELF.test(body);
    var cardBill = CARD_BILL.test(body) || CARD_BILL.test(payee);
    var category = selfTransfer || cardBill ? "other" : categorise(payee);

    return {
      amount: amount,
      isDebit: isDebit,
      payee: payee,
      category: category,
      account: acct ? acct[1] : null,
      bank: bankFrom(sender, body),
      balance: readBalance(body),
      excluded: selfTransfer ? "Not counted \u00b7 moved between your own accounts" : cardBill ? "Not counted \u00b7 a card bill payment" : null
    };
  }

  /* ---------- wire the reader ---------- */

  /* ---------- entrances ---------- */

  var reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
  var risers = Array.prototype.slice.call(document.querySelectorAll(".rise"));

  if (reduced.matches || !("IntersectionObserver" in window)) {
    risers.forEach(function (el) {
      el.classList.add("seen");
    });
  } else {
    var io = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (e) {
          if (!e.isIntersecting) return;
          var group = e.target.parentElement
            ? Array.prototype.slice.call(e.target.parentElement.querySelectorAll(":scope > .rise"))
            : [e.target];
          var i = Math.max(0, group.indexOf(e.target));
          e.target.style.transitionDelay = Math.min(i * 75, 300) + "ms";
          e.target.classList.add("seen");
          io.unobserve(e.target);
        });
      },
      { rootMargin: "0px 0px -8% 0px", threshold: 0.08 }
    );
    risers.forEach(function (el) {
      io.observe(el);
    });
  }

  var form = document.getElementById("reader");
  if (!form) return;

  var text = document.getElementById("sms-body");
  var fromEl = document.getElementById("sms-from");
  var out = document.getElementById("reader-out");
  var foot = document.getElementById("reader-foot");
  var presets = Array.prototype.slice.call(document.querySelectorAll(".preset"));

  function esc(s) {
    return String(s).replace(/[&<>"]/g, function (ch) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[ch];
    });
  }

  function render() {
    var sender = fromEl.textContent.replace(/^From\s+/i, "").trim();
    var r = parse(sender, text.value);

    if (r.skip) {
      out.innerHTML =
        '<p class="reader-empty">' + esc(r.skip) + "</p>";
      foot.innerHTML = "";
      return;
    }

    var mark = MARKS[r.category];
    var meta = [];
    if (r.bank) meta.push(esc(r.bank) + (r.account ? " \u2022\u2022" + esc(r.account) : ""));
    meta.push(esc(LABELS[r.category]));

    out.innerHTML =
      '<div class="row">' +
      '<span class="disc" aria-hidden="true">' + mark + "</span>" +
      '<span><span class="row-payee">' + esc(r.payee) + "</span><br>" +
      '<span class="row-meta">' + meta.join(" \u00b7 ") + "</span></span>" +
      '<span class="row-amount ' + (r.isDebit ? "out" : "in") + '">' +
      (r.isDebit ? "\u2212" : "+") + formatInr(r.amount) +
      "</span></div>";

    var bits = [];
    if (r.balance !== null) bits.push("Balance read: <b>" + formatInr(r.balance) + "</b>");
    if (r.excluded) bits.push(esc(r.excluded));
    bits.push("Read on this page. Nothing was sent anywhere.");
    foot.innerHTML = bits
      .map(function (b) {
        return "<span>" + b + "</span>";
      })
      .join("");
  }

  text.addEventListener("input", function () {
    presets.forEach(function (p) {
      p.setAttribute("aria-pressed", "false");
    });
    render();
  });

  presets.forEach(function (p) {
    p.addEventListener("click", function () {
      presets.forEach(function (o) {
        o.setAttribute("aria-pressed", String(o === p));
      });
      fromEl.textContent = "From " + p.dataset.from;
      text.value = p.dataset.sms;
      render();
    });
  });

  render();

  /* ---------- showcase tabs ---------- */

  var tabs = Array.prototype.slice.call(document.querySelectorAll(".tab"));
  var shot = document.getElementById("plate-shot");
  var shotImg = document.getElementById("plate-img");
  var shotTitle = document.getElementById("plate-title");
  var shotText = document.getElementById("plate-text");

  tabs.forEach(function (t) {
    t.addEventListener("click", function () {
      tabs.forEach(function (o) {
        o.setAttribute("aria-selected", String(o === t));
      });
      shotImg.src = "assets/" + t.dataset.shot + ".png";
      shotImg.alt = t.dataset.alt;
      shotTitle.textContent = t.dataset.title;
      shotText.textContent = t.dataset.text;
      if (shot) {
        shot.classList.remove("drift");
        void shot.offsetWidth;
        shot.classList.add("drift");
      }
    });
  });

  if (shot) {
    window.setTimeout(function () {
      shot.classList.add("drift");
    }, 400);
  }

  /* ---------- faq cards ---------- */

  Array.prototype.slice.call(document.querySelectorAll(".card")).forEach(function (card) {
    card.addEventListener("click", function () {
      var open = card.getAttribute("aria-expanded") === "true";
      Array.prototype.slice.call(document.querySelectorAll(".card")).forEach(function (o) {
        o.setAttribute("aria-expanded", "false");
        o.querySelector(".card-sign").textContent = "+";
      });
      card.setAttribute("aria-expanded", String(!open));
      card.querySelector(".card-sign").textContent = open ? "+" : "\u2212";
    });
  });

})();
