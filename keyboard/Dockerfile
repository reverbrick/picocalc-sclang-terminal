FROM debian:13
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates git python3
RUN curl -fsSL https://downloads.arduino.cc/arduino-cli/arduino-cli_1.3.1_Linux_64bit.tar.gz | tar xz -C /usr/local/bin arduino-cli
ENV ARDUINO_NETWORK_CONNECTION_TIMEOUT=3600s ARDUINO_DIRECTORIES_DATA=/opt/a ARDUINO_DIRECTORIES_USER=/opt/u ARDUINO_BOARD_MANAGER_ADDITIONAL_URLS=https://github.com/stm32duino/BoardManagerFiles/raw/main/package_stmicroelectronics_index.json
RUN arduino-cli core update-index && arduino-cli core install STMicroelectronics:stm32@2.10.0
RUN mkdir -p /opt/u/libraries && git clone -q -b stm32f103r8t6 https://github.com/cuu/XPowersLib.git /opt/u/libraries/XPowersLib && git -C /opt/u/libraries/XPowersLib checkout -q 4744c7e6a5fc57e72996dbae0cd3b1a7e5299bb6 && chmod -R a+rwX /opt
