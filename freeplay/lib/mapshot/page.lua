local HEAD = [==[<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Mapshot</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="stylesheet" href="../leaflet.css">
<style>html,body,#map{height:100%;margin:0;background:#111}</style>
</head><body><div id="map"></div>
<script src="../leaflet.js"></script>
<script>const M=]==]
local TAIL = [==[;
if (!window.L) document.body.textContent = 'Leaflet not found: put leaflet.js, leaflet.css and images/ in the mapshot folder.';
const at = p => L.latLng(-p.y, p.x);
const label = s => { const e = document.createElement('span'); e.textContent = s; return e; };
const Tiles = L.GridLayer.extend({
  createTile(c, done) {
    const size = M.tile_size, box = document.createElement('div');
    const load = up => {
      const n = 2 ** up, x = Math.floor(c.x / n), y = Math.floor(c.y / n), img = new Image();
      img.style.cssText = `position:absolute;width:${size * n}px;height:${size * n}px;left:${(x * n - c.x) * size}px;top:${(y * n - c.y) * size}px`;
      img.onload = () => { box.append(img); done(null, box); };
      img.onerror = () => up < c.z ? load(up + 1) : done(null, box);
      img.src = M.file_prefix + (c.z - up) + '/' + L.Util.template('tile_{x}_{y}.jpg', { x, y });
    };
    box.style.overflow = 'hidden';
    load(0);
    return box;
  }
});
const bounds = L.latLngBounds(at(M.world_min), at(M.world_max));
const map = L.map('map', { crs: L.CRS.Simple, minZoom: -4, maxZoom: M.zoom_max + 3, zoomSnap: 0.5 });
new Tiles({ tileSize: M.tile_size, minNativeZoom: 0, maxNativeZoom: M.zoom_max, minZoom: -4, maxZoom: M.zoom_max + 3, bounds, noWrap: true }).addTo(map);
const dots = (list, color, tip) => L.layerGroup(Object.values(list).map(o =>
  L.circleMarker(at(o.position), { radius: 5, color: color(o) }).bindTooltip(label(o.name), tip)));
const rgb = c => `rgb(${[c.r, c.g, c.b].map(v => Math.round(v * 255))})`;
L.control.layers(null, {
  Players: dots(M.players, o => rgb(o.color)),
  Stations: dots(M.stations, () => '#fff'),
  Tags: dots(M.tags, () => '#fa0', { permanent: true }).addTo(map)
}).addTo(map);
map.fitBounds(bounds);
</script></body></html>
]==]
local Page = {}
function Page.map(info)
    local json = helpers.table_to_json(info):gsub('<', '\\u003c')
    return HEAD .. json .. TAIL
end
function Page.redirect(dir)
    return '<!DOCTYPE html><meta http-equiv="refresh" content="0;url=' .. dir .. '/index.html">'
end
return Page
