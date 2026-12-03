const header = document.querySelector('.site-header');
const menuButton = document.querySelector('.menu-toggle');
const nav = document.querySelector('#main-nav');

function updateHeader() {
  header?.classList.toggle('scrolled', window.scrollY > 24);
}
updateHeader();
window.addEventListener('scroll', updateHeader, { passive: true });

menuButton?.addEventListener('click', () => {
  const open = menuButton.getAttribute('aria-expanded') !== 'true';
  menuButton.setAttribute('aria-expanded', String(open));
  menuButton.setAttribute('aria-label', open ? 'Close menu' : 'Open menu');
  nav?.classList.toggle('open', open);
});

nav?.querySelectorAll('a').forEach((link) => link.addEventListener('click', () => {
  nav.classList.remove('open');
  menuButton?.setAttribute('aria-expanded', 'false');
  menuButton?.setAttribute('aria-label', 'Open menu');
}));

const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
const revealItems = document.querySelectorAll('.reveal');
if ('IntersectionObserver' in window && !reduceMotion) {
  const observer = new IntersectionObserver((entries, currentObserver) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add('is-visible');
        currentObserver.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12, rootMargin: '0px 0px -35px' });
  revealItems.forEach((item) => observer.observe(item));
} else {
  revealItems.forEach((item) => item.classList.add('is-visible'));
}

document.querySelector('#year').textContent = new Date().getFullYear();

const form = document.querySelector('#demo-form');
const status = document.querySelector('#form-status');
const requiredFields = [
  ['name', 'name-error', 'Please enter your name.'],
  ['email', 'email-error', 'Enter a valid email address.'],
  ['region', 'region-error', 'Please enter your country or region.'],
  ['interest', 'interest-error', 'Choose an area of interest.'],
];

form?.addEventListener('submit', (event) => {
  event.preventDefault();
  let firstInvalid = null;
  requiredFields.forEach(([name, errorId, message]) => {
    const field = form.elements.namedItem(name);
    const error = document.querySelector(`#${errorId}`);
    let fieldMessage = '';
    if (!field.value.trim()) fieldMessage = message;
    else if (name === 'email' && !field.validity.valid) fieldMessage = 'Enter a valid email address.';
    field.classList.toggle('field-invalid', Boolean(fieldMessage));
    error.textContent = fieldMessage;
    field.setAttribute('aria-invalid', String(Boolean(fieldMessage)));
    if (fieldMessage && !firstInvalid) firstInvalid = field;
  });

  if (firstInvalid) {
    status.textContent = 'Please check the highlighted fields.';
    firstInvalid.focus();
    return;
  }

  // Backend integration point: POST the validated FormData to the approved
  // demo request endpoint here. Until configured, don't imply it was sent.
  status.innerHTML = '<strong>Thank you!</strong> In the meantime, <a href="#tour">watch the tour</a> '
    + 'and <a href="#download">download the app</a> to try it.';
});

requiredFields.forEach(([name]) => {
  const field = form?.elements.namedItem(name);
  field?.addEventListener('input', () => {
    field.classList.remove('field-invalid');
    field.setAttribute('aria-invalid', 'false');
    document.querySelector(`#${name}-error`).textContent = '';
  });
  field?.addEventListener('change', () => {
    field.classList.remove('field-invalid');
    field.setAttribute('aria-invalid', 'false');
    document.querySelector(`#${name}-error`).textContent = '';
  });
});
