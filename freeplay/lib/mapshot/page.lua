local HTML = [==[<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Mapshot</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="stylesheet" href="../leaflet.css">
<link rel="stylesheet" href="map.css">
</head><body><div id="map"></div>
<script src="../leaflet.js"></script>
<script src="map.js"></script></body></html>
]==]
local CSS = [==[html,body,#map{height:100%;margin:0;background:#111}
.leaflet-control-layers-expanded{max-width:320px}
]==]
local JS = [==[;
if (!window.L) document.body.textContent = 'Leaflet not found: put leaflet.js, leaflet.css and images/ in the mapshot folder.';
const at = p => L.latLng(-p.y, p.x);
const plain = s => s.replace(/\[\/?(color|font)\b[^\]]*\]/g, '').replace(/\[[\w-]+=([^\]]+)\]/g, ' $1 ').trim() || s;
const label = s => { const e = document.createElement('span'); e.textContent = plain(s); return e; };
const Tiles = L.GridLayer.extend({
  createTile(c, done) {
    const M = this.options.surface, size = M.tile_size, box = document.createElement('div');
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
const map = L.map('map', { crs: L.CRS.Simple, zoomSnap: 0.5 });
const layers = SURFACES.map(M => new Tiles({ surface: M, tileSize: M.tile_size, minNativeZoom: 0, maxNativeZoom: M.zoom_max,
  minZoom: -4, maxZoom: M.zoom_max + 3, bounds: L.latLngBounds(at(M.world_min), at(M.world_max)), noWrap: true }));
const players = L.layerGroup(), stations = L.layerGroup(), tags = L.layerGroup().addTo(map);
const fill = (group, list, color, tip) => {
  group.clearLayers();
  for (const o of Object.values(list)) L.circleMarker(at(o.position), { radius: 5, color: color(o) }).bindTooltip(label(o.name), tip).addTo(group);
};
const rgb = c => `rgb(${[c.r, c.g, c.b].map(v => Math.round(v * 255))})`;
const show = layer => {
  const M = layer.options.surface;
  map.fitBounds(layer.options.bounds, { animate: false });
  fill(players, M.players, o => rgb(o.color));
  fill(stations, M.stations, () => '#fff');
  fill(tags, M.tags, () => '#fa0', { permanent: true });
};
const control = L.control.layers(null, { Players: players, Stations: stations, Tags: tags }).addTo(map);
layers.forEach(layer => control.addBaseLayer(layer, label(layer.options.surface.name).innerHTML));
map.on('baselayerchange', e => show(e.layer));
layers[0].addTo(map);
show(layers[0]);
]==]
local Page = {}
function Page.files(infos)
    return {
        ['index.html'] = HTML,
        ['map.css'] = CSS,
        ['map.js'] = 'const SURFACES=' .. helpers.table_to_json(infos) .. JS,
    }
end
function Page.redirect(dir)
    return '<!DOCTYPE html><meta http-equiv="refresh" content="0;url=' .. dir .. '/index.html">'
end
return Page
