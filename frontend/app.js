const $ = (selector) => document.querySelector(selector);
const state = { products: [], cart: new Map(), filter: "all", sort: "featured", busy: false };
const money = (value) => new Intl.NumberFormat("en-IN", { style: "currency", currency: "INR", maximumFractionDigits: 0 }).format(Number(value) || 0);
const productMeta = {
  "SKU-1001": { category: "audio", label: "AUDIO", emoji: "🎧", art: "art-audio", tag: "BESTSELLER", description: "Immersive sound for focus time, commute time and everything in between." },
  "SKU-1002": { category: "workspace", label: "WORKSPACE", emoji: "⌨️", art: "art-workspace", tag: "DESK FAVOURITE", description: "A satisfying, considered setup for the way you work and create." },
  "SKU-1003": { category: "accessories", label: "ACCESSORIES", emoji: "🔌", art: "art-accessories", tag: "EVERYDAY ESSENTIAL", description: "One neat little upgrade to keep all your everyday connections close." }
};
const fallbackMeta = { category: "accessories", label: "EVERYDAY", emoji: "✦", art: "art-accessories", tag: "CURATED PICK", description: "A thoughtful everyday essential, selected for your routine." };

function toast(message) {
  const el = $("#toast");
  el.textContent = message;
  el.classList.add("show");
  window.clearTimeout(toast.timer);
  toast.timer = window.setTimeout(() => el.classList.remove("show"), 2300);
}
function metaFor(product) { return productMeta[product.id] || fallbackMeta; }
function setApiStatus(online) {
  const el = $("#api-status");
  el.classList.toggle("offline", !online);
  el.innerHTML = online ? "<i></i> LIVE CATALOG" : "<i></i> API OFFLINE";
}
async function loadProducts() {
  try {
    const response = await fetch("/products", { headers: { Accept: "application/json" } });
    if (!response.ok) throw new Error("Catalog API returned " + response.status);
    const data = await response.json();
    state.products = data.items || [];
    setApiStatus(true);
    renderProducts();
  } catch (error) {
    setApiStatus(false);
    $("#product-grid").innerHTML = '<div class="empty-products" style="grid-column:1/-1"><strong>Catalog is taking a moment.</strong><br>Check the API connection and refresh this page.</div>';
    $("#product-count").textContent = "Catalog unavailable";
  }
}
function visibleProducts() {
  let list = [...state.products];
  if (state.filter !== "all") list = list.filter((p) => metaFor(p).category === state.filter);
  if (state.sort === "price-low") list.sort((a,b) => a.price - b.price);
  if (state.sort === "price-high") list.sort((a,b) => b.price - a.price);
  return list;
}
function renderProducts() {
  const list = visibleProducts();
  $("#product-count").textContent = state.products.length + " CONSIDERED PICKS";
  $("#all-count").textContent = String(state.products.length).padStart(2, "0");
  if (!list.length) {
    $("#product-grid").innerHTML = '<div class="empty-products" style="grid-column:1/-1">No products in this edit just yet.</div>';
    return;
  }
  $("#product-grid").innerHTML = list.map((product, index) => {
    const meta = metaFor(product);
    const stock = Number(product.stock) || 0;
    return `<article class="product-card">
      <div class="product-art ${meta.art}">
        <span class="art-number">0${index + 1} / 0${state.products.length}</span>
        <span class="art-tag">${meta.tag}</span>
        <span class="art-emoji" aria-hidden="true">${meta.emoji}</span>
      </div>
      <div class="product-info">
        <div class="product-category">${meta.label}</div>
        <h3>${escapeHtml(product.name)}</h3>
        <div class="product-description">${meta.description}</div>
        <div class="product-bottom"><span class="price">${money(product.price)}</span>
          <button class="add-button" data-add="${escapeHtml(product.id)}" aria-label="Add ${escapeHtml(product.name)} to bag" ${stock < 1 ? "disabled" : ""}>+</button>
        </div>
        <div class="stock-note">${stock > 0 ? stock + " in stock · " + escapeHtml(product.id) : "Currently unavailable"}</div>
      </div>
    </article>`;
  }).join("");
}
function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({ "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&#39;" }[char]));
}
function cartItems() {
  return [...state.cart.entries()].map(([id, quantity]) => {
    const product = state.products.find((p) => p.id === id);
    return product ? { product, quantity, meta: metaFor(product) } : null;
  }).filter(Boolean);
}
function renderCart() {
  const items = cartItems();
  const count = items.reduce((sum, item) => sum + item.quantity, 0);
  const subtotal = items.reduce((sum, item) => sum + Number(item.product.price) * item.quantity, 0);
  $("#cart-count").textContent = count;
  $("#drawer-count").textContent = "(" + count + ")";
  $("#cart-subtotal").textContent = money(subtotal);
  $("#checkout-button").disabled = !count || state.busy;
  $("#cart-items").innerHTML = items.length ? items.map(({ product, quantity, meta }) => `
    <div class="cart-row">
      <div class="cart-thumb">${meta.emoji}</div>
      <div><h4>${escapeHtml(product.name)}</h4><small>${money(product.price)} · ${escapeHtml(product.id)}</small>
        <div class="qty-control"><button data-qty="${escapeHtml(product.id)}" data-delta="-1" aria-label="Decrease quantity">−</button><span>${quantity}</span><button data-qty="${escapeHtml(product.id)}" data-delta="1" aria-label="Increase quantity">+</button></div>
      </div>
      <span class="cart-row-price">${money(Number(product.price) * quantity)}</span>
    </div>`).join("") : '<div class="empty-bag"><span>○</span><h3>Your bag is taking a breather.</h3><p>Add something useful from the collection.</p></div>';
}
function openCart() {
  $("#cart-drawer").classList.add("open");
  $("#cart-drawer").setAttribute("aria-hidden", "false");
  $("#drawer-backdrop").classList.add("open");
}
function closeCart() {
  $("#cart-drawer").classList.remove("open");
  $("#cart-drawer").setAttribute("aria-hidden", "true");
  $("#drawer-backdrop").classList.remove("open");
}
async function checkout() {
  const items = cartItems();
  if (!items.length || state.busy) return;
  state.busy = true;
  $("#checkout-button").disabled = true;
  $("#checkout-button").textContent = "Placing your order…";
  $("#checkout-message").textContent = "Connecting to Orders service…";
  const customerId = "web-" + Math.random().toString(36).slice(2, 9);
  const placed = [];
  try {
    for (const item of items) {
      const response = await fetch("/orders", {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: JSON.stringify({ customer_id: customerId, product_id: item.product.id, quantity: item.quantity })
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.detail || "Order could not be placed.");
      placed.push(result);
    }
    state.cart.clear();
    renderCart();
    const ids = placed.map((order) => order.order_id);
    $("#checkout-message").innerHTML = '<strong>✓ Order placed successfully!</strong><br>' + ids.map((id) => '<span class="order-id">' + escapeHtml(id) + '</span>').join("<br>");
    toast("Your order is confirmed. Nice choice!");
  } catch (error) {
    $("#checkout-message").textContent = "We couldn't complete checkout: " + error.message;
    $("#checkout-message").classList.add("error");
  } finally {
    state.busy = false;
    $("#checkout-button").textContent = "Place demo order ↗";
    $("#checkout-button").disabled = state.cart.size === 0;
  }
}
async function lookupOrder(event) {
  event.preventDefault();
  const id = $("#lookup-id").value.trim();
  if (!id) return;
  const result = $("#lookup-result");
  result.classList.remove("error");
  result.textContent = "Looking up your order…";
  try {
    const response = await fetch("/orders/" + encodeURIComponent(id));
    const data = await response.json();
    if (!response.ok) throw new Error(data.detail || "Order not found");
    result.innerHTML = '<strong>✓ ' + escapeHtml(data.status) + '</strong> · ' + escapeHtml(data.product_id) + ' · Qty ' + escapeHtml(data.quantity) + '<br><span>Order ID: ' + escapeHtml(data.order_id) + '</span>';
  } catch (error) {
    result.classList.add("error");
    result.textContent = error.message;
  }
}
$("#product-grid").addEventListener("click", (event) => {
  const button = event.target.closest("[data-add]");
  if (!button) return;
  const id = button.dataset.add;
  const product = state.products.find((item) => item.id === id);
  if (!product) return;
  const next = (state.cart.get(id) || 0) + 1;
  if (next > Number(product.stock)) return toast("That's all the available stock for now.");
  state.cart.set(id, next);
  renderCart();
  toast(product.name + " added to your bag.");
});
$("#cart-items").addEventListener("click", (event) => {
  const button = event.target.closest("[data-qty]");
  if (!button) return;
  const id = button.dataset.qty;
  const next = (state.cart.get(id) || 0) + Number(button.dataset.delta);
  if (next <= 0) state.cart.delete(id);
  else state.cart.set(id, next);
  renderCart();
});
document.querySelectorAll("[data-filter]").forEach((button) => button.addEventListener("click", () => {
  state.filter = button.dataset.filter;
  document.querySelectorAll("[data-filter]").forEach((item) => item.classList.toggle("selected", item === button));
  renderProducts();
}));
$("#sort-products").addEventListener("change", (event) => { state.sort = event.target.value; renderProducts(); });
$("#open-cart").addEventListener("click", openCart);
$("#close-cart").addEventListener("click", closeCart);
$("#drawer-backdrop").addEventListener("click", closeCart);
$("#checkout-button").addEventListener("click", checkout);
$("#lookup-form").addEventListener("submit", lookupOrder);
loadProducts();
renderCart();
