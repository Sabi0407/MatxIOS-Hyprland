-- INDEX DES RACCOURCIS (24/12/2026)
-- Pendant le chargement de la config, chaque hl.bind est noté : fichier, ligne, touches écrites, options, action (commande ou
-- dispatcher et ses arguments), touche réelle vue par Hyprland (modmask, key, submap). Un raccourci sans description reçoit
-- la première ligne du bloc de commentaires collé au-dessus de lui (visible dans `hyprctl binds`).
-- fin(), appelée tout en bas de hyprland.lua, remet les fonctions d'origine et écrit $XDG_RUNTIME_DIR/hypr-raccourcis.json.
-- La carte des raccourcis de l'île le lit avec la liste réelle de `hyprctl -j binds` (Scripts/quickshell/hypr-keybinds-data.py) :
-- modes à touches et raccourcis des autres fichiers compris, sans réexécuter keybindings.lua avec un faux hl.
-- Toute erreur ici est rattrapée : au pire l'index est incomplet, jamais un raccourci perdu.

local M = {}
local entrees = {}
local infos = setmetatable({}, { __mode = "k" })   -- dispatcher créé → { nom, args }
local sources = {}                                 -- fichier source → ses lignes (lu une seule fois)
local originaux = {}                               -- { table, clé, fonction d'origine }
local SORTIE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr-raccourcis.json"

local function lignes_de(source)
    if sources[source] ~= nil then return sources[source] end
    local chemin = type(source) == "string" and source:match("^@(.+)$")
    local t = false
    if chemin then
        local f = io.open(chemin, "r")
        if f then
            t = {}
            for l in f:lines() do t[#t + 1] = l end
            f:close()
        end
    end
    sources[source] = t
    return t
end

-- Première ligne du bloc de commentaires collé au-dessus de la ligne n (les séparateurs « ─── » arrêtent la remontée).
local function commentaire_au_dessus(source, n)
    local t = lignes_de(source)
    if not t then return nil end
    local premiere
    for i = n - 1, 1, -1 do
        local c = t[i] and t[i]:match("^%s*%-%-%s?(.*)$")
        if not c or c:find("^─") then break end
        premiere = c
    end
    if premiere then premiere = premiere:gsub("%s+$", "") end
    if premiere == nil or premiere == "" then return nil end
    return premiere
end

-- Dispatchers : on note le nom et les arguments de chaque dispatcher créé (pour le libellé de la carte).
local function envelopper(espace, prefixe)
    if type(espace) ~= "table" then return end
    for nom, fn in pairs(espace) do
        if type(fn) == "function" then
            originaux[#originaux + 1] = { espace, nom, fn }
            espace[nom] = function(...)
                local d = fn(...)
                local a = ...   -- premier argument (les « ... » ne se lisent pas dans la fonction imbriquée)
                pcall(function()
                    if d == nil then return end
                    local args
                    if type(a) == "table" then
                        args = {}
                        for k, v in pairs(a) do args[tostring(k)] = tostring(v) end
                    elseif a ~= nil then
                        args = tostring(a)
                    end
                    infos[d] = { nom = prefixe .. nom, args = args }
                end)
                return d
            end
        end
    end
end

local function preparer(info, touches, action, opts)
    local o = {}
    if type(opts) == "table" then
        for k, v in pairs(opts) do o[k] = v end
    end
    local explicite = o.description or o.desc
    local auto = info and commentaire_au_dessus(info.source, info.currentline or 0) or nil
    if not explicite and auto then o.description = auto end
    local e = {
        fichier = info and tostring(info.source or ""):gsub("^@", "") or "",
        ligne = info and info.currentline or 0,
        touches = tostring(touches),
        souris = o.mouse == true, verrou = o.locked == true, repete = o.repeating == true,
        relache = o.release == true, long = o.long_press == true,
        description = explicite, commentaire = auto,
    }
    if type(action) == "function" then
        e.action = { nom = "fonction" }
    else
        e.action = infos[action] or { nom = "inconnu" }
    end
    return o, e
end

local function completer(e, kb)
    if kb == nil then return end
    e.modmask = kb.modmask
    e.touche = tostring(kb.key or "")
    e.keycode = kb.keycode
    e.submap = kb.submap or ""
end

-- JSON minimal (chaînes, nombres, booléens, tableaux, objets).
local function json(v)
    local t = type(v)
    if t == "string" then
        return '"' .. v:gsub('[%c"\\]', function(c)
            local s = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }
            return s[c] or string.format("\\u%04x", c:byte())
        end) .. '"'
    elseif t == "number" then
        return (v == math.floor(v)) and string.format("%d", v) or tostring(v)
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "table" then
        if #v > 0 then
            local p = {}
            for _, x in ipairs(v) do p[#p + 1] = json(x) end
            return "[" .. table.concat(p, ",") .. "]"
        end
        local p = {}
        for k, x in pairs(v) do p[#p + 1] = json(tostring(k)) .. ":" .. json(x) end
        return "{" .. table.concat(p, ",") .. "}"
    end
    return "null"
end

local bind_orig = hl.bind
if type(bind_orig) == "function" then
    hl.bind = function(touches, action, opts)
        -- Niveau 2 = la ligne qui appelle hl.bind (à lire ici : dans pcall, un niveau C s'intercalerait).
        local info = debug.getinfo(2, "Sl")
        local ok, o, e = pcall(preparer, info, touches, action, opts)
        if not ok then return bind_orig(touches, action, opts) end
        local kb = bind_orig(touches, action, o)
        pcall(completer, e, kb)
        entrees[#entrees + 1] = e
        return kb
    end
end
envelopper(hl.dsp, "")
for _, ns in ipairs({ "window", "group", "workspace", "cursor" }) do
    envelopper(hl.dsp[ns], ns .. ".")
end

function M.fin()
    if type(bind_orig) == "function" then hl.bind = bind_orig end
    for i = #originaux, 1, -1 do
        local o = originaux[i]
        o[1][o[2]] = o[3]
    end
    pcall(function()
        local f = io.open(SORTIE .. ".tmp", "w")
        if not f then return end
        f:write(json({ version = 1, raccourcis = entrees }), "\n")
        f:close()
        os.rename(SORTIE .. ".tmp", SORTIE)
    end)
end

return M
