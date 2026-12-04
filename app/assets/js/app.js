import "phoenix_html"

// menu no celular
const toggle = document.querySelector(".nav__toggle")
const links = document.querySelector(".nav__links")
if (toggle && links) {
  toggle.addEventListener("click", () => {
    const open = links.classList.toggle("is-open")
    toggle.setAttribute("aria-expanded", String(open))
  })
}

// aviso some sozinho
setTimeout(() => {
  document.querySelectorAll(".toast").forEach(el => el.classList.remove("is-visible"))
}, 5000)
