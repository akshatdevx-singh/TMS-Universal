import type { AppLanguage } from '../services/types';

const ERROR_MESSAGES: Record<string, Record<AppLanguage, string>> = {
  not_authorised: {
    en: 'You are not authorised to perform this action.',
    hi: 'आपको यह काम करने की अनुमति नहीं है।',
  },
  owner_only: {
    en: 'Only the workspace Owner can perform this action.',
    hi: 'यह काम केवल वर्कस्पेस ओनर ही कर सकते हैं।',
  },
  close_water_period_first: {
    en: 'Please close the common water period before proceeding.',
    hi: 'आगे बढ़ने से पहले कॉमन पानी का पीरियड बंद करें।',
  },
  previous_period_unbilled: {
    en: 'Please generate the previous billing period first.',
    hi: 'कृपया पहले पिछला बिल बनाएं।',
  },
  reading_lower_than_previous: {
    en: 'Meter reading cannot be lower than the previous reading.',
    hi: 'मीटर रीडिंग पिछली रीडिंग से कम नहीं हो सकती।',
  },
  request_id_reused: {
    en: 'This request was already submitted with different details. Please refresh and try again.',
    hi: 'यह अनुरोध पहले ही अलग जानकारी के साथ भेजा जा चुका है। कृपया रीफ्रेश करके फिर से प्रयास करें।',
  },
};

export function mapBackendError(code: string, language: AppLanguage): string {
  const entry = ERROR_MESSAGES[code];
  if (entry) return entry[language];
  return language === 'hi'
    ? 'अनुरोध पूरा नहीं हो सका। कृपया फिर से प्रयास करें।'
    : 'Unable to complete the request. Please try again.';
}
