import { defineConfig } from 'vitepress'

// Both sidebars use the same paths so translations stay on corresponding pages.
const sections = [
  ['Play', 'Игрокам', [
    ['Quick start', 'Быстрый старт', 'getting-started'],
    ['Configure the game', 'Настройка игры', 'tutorials/Change%20basic%20configuration'],
    ['FAQ', 'Частые вопросы', 'faq'],
    ['Troubleshooting', 'Решение проблем', 'troubleshooting'],
    ['Settings menu', 'Меню настроек', 'systems/menu'],
    ['Maps', 'Карты', 'information/More%20maps'],
  ]],
  ['Server administration', 'Администраторам', [
    ['Settings and commands', 'Настройки и команды', 'reference/settings'],
    ['Navigation and routes', 'Навигация и маршруты', 'systems/navigation'],
    ['Testing and diagnostics', 'Тестирование и диагностика', 'systems/testing'],
  ]],
  ['Create and extend', 'Авторам контента', [
    ['GLua examples', 'Примеры GLua', 'examples'],
    ['Custom actors', 'Свои акторы', 'tutorials/Creating-Custom-NPCs'],
    ['Edit actors', 'Изменение акторов', 'tutorials/Modification-of-Existing-NPCs'],
    ['Actor settings', 'Параметры акторов', 'tutorials/Actor-Config-Settings'],
  ]],
  ['Gameplay systems', 'Игровые системы', [
    ['Bodies and brains', 'Тела и поведение', 'systems/brains'],
    ['Ghost crowd', 'Фоновая толпа', 'systems/ghost-crowd'],
    ['Conversations', 'Разговоры', 'systems/conversations'],
    ['Arrest', 'Арест', 'systems/arrest'],
    ['Wanted', 'Розыск', 'systems/wanted'],
    ['Vehicles', 'Транспорт', 'systems/vehicles'],
    ['Gangs', 'Банды', 'systems/gangs'],
    ['Medics and bodies', 'Медики и тела', 'systems/medics'],
    ['Voices', 'Голоса', 'systems/voices'],
    ['Scenic scenes', 'Сценические сцены', 'systems/scenic'],
  ]],
  ['Development', 'Разработчикам', [
    ['Actor API', 'API актора', 'classes/actor/index'],
    ['Server API', 'Серверный API', 'reference/server'],
    ['Hooks and extensions', 'Хуки и расширения', 'reference/hooks'],
    ['Client API', 'Клиентский API', 'reference/client'],
    ['Shared API', 'Общий API', 'reference/shared'],
    ['Architecture', 'Архитектура', 'architecture'],
    ['Maintaining the docs', 'Сопровождение документации', 'ai'],
    ['Building the docs', 'Сборка документации', 'contributing'],
  ]],
  ['History and compatibility', 'История и совместимость', [
    ['Version history', 'История версий', 'history'],
    ['Comparison with 1.13', 'Сравнение с 1.13', 'migration'],
    ['Core engineering audit', 'Инженерный аудит Core', 'core-audit'],
  ]],
]

function sidebar(language, prefix) {
  return sections.map(([english, russian, pages]) => ({
    text: language === 'ru' ? russian : english,
    collapsed: false,
    items: pages.map(([englishTitle, russianTitle, path]) => ({
      text: language === 'ru' ? russianTitle : englishTitle,
      link: `${prefix}${path}.html`,
    })),
  }))
}

export default defineConfig({
  title: 'Background NPCs',
  description: 'Setup, practical examples and Lua API for Background NPCs',
  base: '/background-citizens/',
  cleanUrls: false,
  sitemap: { hostname: 'https://shark-vil.github.io/background-citizens/' },
  locales: {
    root: {
      label: 'English',
      lang: 'en',
      themeConfig: { sidebar: sidebar('en', '/') },
    },
    ru: {
      label: 'Русский',
      lang: 'ru',
      description: 'Настройка, рабочие примеры и Lua API для Background NPCs',
      themeConfig: {
        sidebar: sidebar('ru', '/ru/'),
        langMenuLabel: 'Язык',
        sidebarMenuLabel: 'Разделы',
        outline: { label: 'На этой странице' },
        returnToTopLabel: 'Наверх',
        darkModeSwitchLabel: 'Тема оформления',
        lightModeSwitchTitle: 'Включить светлую тему',
        darkModeSwitchTitle: 'Включить тёмную тему',
        docFooter: { prev: 'Предыдущая', next: 'Следующая' },
      },
    },
  },
  themeConfig: {
    socialLinks: [
      { icon: 'github', link: 'https://github.com/Shark-vil/background-citizens' },
      { icon: 'discord', link: 'https://discord.gg/wZwtQTU' },
      { icon: 'youtube', link: 'https://www.youtube.com/channel/UCceZ68lbnrBGBPXgMPBOfoA' },
    ],
    search: {
      provider: 'local',
      options: {
        locales: {
          ru: {
            translations: {
              button: { buttonText: 'Поиск', buttonAriaLabel: 'Поиск по документации' },
              modal: {
                noResultsText: 'Ничего не найдено',
                resetButtonTitle: 'Очистить поиск',
                footer: { selectText: 'выбрать', navigateText: 'перейти', closeText: 'закрыть' },
              },
            },
          },
        },
      },
    },
  },
})
