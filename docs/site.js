const header = document.querySelector('header');
const toggle = document.querySelector('.menu');
const links = [...document.querySelectorAll('nav a')];
const sections = links.map(link => document.querySelector(link.hash));
function highlight() {
  header.classList.toggle('scrolled', window.scrollY > 25);
  const end = window.scrollY + innerHeight > document.documentElement.scrollHeight - 3;
  const current = end ? sections.length - 1 : sections.reduce((index, section, i) =>
    section.getBoundingClientRect().top < innerHeight * 0.45 ? i : index, 0);
  links.forEach((link,i) => {
    if (i === current) link.setAttribute('aria-current','location');
    else link.removeAttribute('aria-current');
  });
}
highlight();
window.addEventListener('scroll', highlight, {passive:true});
window.addEventListener('resize', highlight);
function menu(open) {
  header.classList.toggle('open', open);
  toggle.setAttribute('aria-expanded', String(open));
}
toggle.onclick = () => menu(!header.classList.contains('open'));
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && header.classList.contains('open')) {
    menu(false);
    toggle.focus();
  }
});
document.addEventListener('click',e=>{ if (!toggle.contains(e.target)) menu(false) });
const video = document.querySelector('video');
const play = () => video.play().catch(() => video.parentElement.classList.add('played'));
video.addEventListener('play', () => video.parentElement.classList.add('played'));
video.addEventListener('ended', () => video.parentElement.classList.remove('played'));
document.querySelector('#start').onclick = play;
document.querySelector('.watch').onclick = play;
const image = document.querySelector('#preview');
const themes = [...document.querySelectorAll('.choices button')];
themes.forEach(button => button.onclick = () => {
  themes.forEach(b => b.setAttribute('aria-pressed',String(b === button)));
  image.src = 'media/' + button.dataset.img + '.webp';
  image.alt = 'Nightwave menu in ' + button.textContent;
  image.parentElement.style.setProperty('--glow',button.style.getPropertyValue('--tone'));
});
