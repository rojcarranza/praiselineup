// Reads the chord page the person is looking at. Safari runs this file in the page when PraiseLineup is picked in the share sheet
// (NSExtensionJavaScriptPreprocessingFile) and hands the answer to the share panel. Chrome hands over only the page's link, so the panel
// loads that page in a hidden web view and runs this same file there (SharePage.swift calls `collect`).
// It only collects; `SharedPage.swift` decides which block is the song, what the title is and which key the page states.
// biome-ignore lint/correctness/noUnusedVariables: Safari looks for the object by this name
var ExtensionPreprocessingJS = {
    maxBlocks: 60,
    maxLength: 60000,

    schema: () => {
        var found = {};
        var scripts = document.querySelectorAll('script[type="application/ld+json"]');
        function names(value) {
            if (!value) return "";
            if (typeof value === "string") return value;
            if (Array.isArray(value)) return value.map(names).filter(Boolean).join("; ");
            return value.name || "";
        }
        function visit(node) {
            if (!node || typeof node !== "object") return;
            if (Array.isArray(node)) { node.forEach(visit); return; }
            var type = [].concat(node["@type"] || []).join(" ");
            if (/MusicComposition|MusicRecording|CreativeWork|Article/.test(type) && !found.name && node.name) {
                found.name = String(node.name);
                found.artist = names(node.byArtist) || names(node.composer) || names(node.author);
            }
            if (node["@graph"]) visit(node["@graph"]);
        }
        for (let i = 0; i < scripts.length; i++) {
            try { visit(JSON.parse(scripts[i].textContent)); } catch { }
        }
        return found;
    },

    blocks: function () {
        var out = [];
        var elements = document.querySelectorAll("pre, textarea");
        for (let i = 0; i < elements.length && out.length < this.maxBlocks; i++) {
            const element = elements[i];
            // biome-ignore lint/performance/useDomNodeTextContent: textContent drops the line breaks a <br> shows, joining the chart's lines
            const text = (element.tagName === "TEXTAREA" ? element.value : (element.innerText || element.textContent)) || "";
            if (text.trim().length === 0) continue;
            const holder = element.closest("[data-key]");
            out.push({ text: text.slice(0, this.maxLength), key: holder ? holder.getAttribute("data-key") : "" });
        }
        return out;
    },

    collect: function () {
        // biome-ignore lint/performance/useDomNodeTextContent: textContent also returns scripts and hidden text
        var body = document.body ? (document.body.innerText || "") : "";
        return {
            title: document.title || "",
            url: location.href,
            selection: String(window.getSelection ? window.getSelection() : "").slice(0, this.maxLength),
            blocks: this.blocks(),
            bodyText: body.slice(0, this.maxLength),
            schema: this.schema()
        };
    },

    run: function (args) { args.completionFunction(this.collect()); },
    finalize: () => { }
};
