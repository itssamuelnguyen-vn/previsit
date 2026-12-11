# The clinic's contact, fake demo data (BR-060): the 028 area code is Ho Chi Minh City, the rest is zeros. Data, not
# UI text, so it is not in the locale files; the words around it are. The address is written the Vietnamese way on
# every page, the way it would be on a letter, and is marked lang="vi". No "Quận": districts were abolished on
# 1 July 2025, an address now has only the ward (phường) and the city.
module ClinicContact
  PHONE = "028 0000 0000"
  PHONE_URI = "tel:+842800000000"
  ADDRESS = "1 Đường Mẫu, Phường Sài Gòn, TP. Hồ Chí Minh"
end
