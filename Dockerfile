FROM niicloudoperation/notebook:feature-lab

USER root

# Jenkins, Tinyproxy and Supervisor
RUN apt-get update && apt-get install -yq supervisor tinyproxy gnupg curl ca-certificates \
    && sh -c 'wget -q -O - https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key | sudo tee \
       /usr/share/keyrings/jenkins-keyring.asc > /dev/null' \
    && sh -c 'echo deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/ > \
       /etc/apt/sources.list.d/jenkins.list' \
    && apt-get update && apt-get install -yq openjdk-21-jdk jenkins \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Server Proxy and papermill
RUN pip --no-cache-dir install jupyter-server-proxy papermill && \
    jupyter server extension enable --sys-prefix jupyter_server_proxy

# Selenium
# Xvfb + Chrome
RUN sh -c 'wget -q -O - https://dl-ssl.google.com/linux/linux_signing_key.pub | gpg --dearmor > \
       /usr/share/keyrings/google-chrome.gpg' \
    && sh -c 'echo deb [signed-by=/usr/share/keyrings/google-chrome.gpg] http://dl.google.com/linux/chrome/deb/ stable main >> \
       /etc/apt/sources.list.d/google.list' \
    && apt-get update && apt-get install -y xvfb google-chrome-stable \
    && rm -rf /var/lib/apt/lists/*

# Desktop (XFCE over VNC) proxied by Jupyter at /desktop/
RUN apt-get update && apt-get install -yq dbus-x11 xfce4 xfce4-panel xfce4-session xfce4-settings \
       xubuntu-icon-theme tigervnc-standalone-server \
    && apt-get clean && rm -rf /var/lib/apt/lists/* \
    && sed -i 's/^enabled=True/enabled=False/' /etc/xdg/user-dirs.conf \
    && grep -q '^enabled=False' /etc/xdg/user-dirs.conf \
    && pip --no-cache-dir install jupyter-remote-desktop-proxy

# Chrome on the desktop cannot create its sandbox under the default seccomp profile of Docker;
# relaxing the profile instead makes the XFCE session crash (image loaders fail in bwrap)
RUN printf '#!/bin/sh\nexec /usr/bin/google-chrome-stable --no-sandbox "$@"\n' > /usr/local/bin/google-chrome-desktop \
    && chmod +x /usr/local/bin/google-chrome-desktop \
    && update-alternatives --install /usr/bin/x-www-browser x-www-browser /usr/local/bin/google-chrome-desktop 300 \
    && sed -i 's#^Exec=/usr/bin/google-chrome-stable#Exec=/usr/local/bin/google-chrome-desktop#' \
       /usr/share/applications/google-chrome.desktop \
    && grep -q '^Exec=/usr/local/bin/google-chrome-desktop' /usr/share/applications/google-chrome.desktop

COPY . /opt/jupyter-with-jenkins/resource

# ChromeDriver
RUN cd /usr/local/sbin/ && \
    dpkg -s google-chrome-stable | grep Version && \
    export CHROME_MAJOR_VERSION=$(dpkg -s google-chrome-stable | grep Version | sed -r 's/Version: ([0-9]+\.[0-9\.]+)-[0-9]*/\1/') && \
    echo CHROME_MAJOR_VERSION=${CHROME_MAJOR_VERSION} && \
    wget -O /opt/jupyter-with-jenkins/resource/chromedriver-linux64.zip $(python3 /opt/jupyter-with-jenkins/resource/util/resolve-chromedriver-url.py --chrome-version ${CHROME_MAJOR_VERSION} --platform linux64) && \
    unzip /opt/jupyter-with-jenkins/resource/chromedriver-linux64.zip && \
    chmod +x chromedriver-linux64/chromedriver && \
    ln -s /usr/local/sbin/chromedriver-linux64/chromedriver /usr/local/sbin/chromedriver && \
    rm /opt/jupyter-with-jenkins/resource/chromedriver-linux64.zip

RUN pip --no-cache-dir install selenium webauthn

# Playwright
RUN pip --no-cache-dir install pytest-playwright && \
    playwright install

# AWSCLI
RUN mamba install --quiet --yes awscli passlib && mamba clean --all -f -y

# Scripts for Jenkins/Supervisor
# Jenkins keeps its war and temporary files out of /tmp, as the Jenkins package does for its war,
# so that cleaning /tmp leaves it running
RUN mkdir -p /var/cache/jupyter-with-jenkins/jenkins-war /var/cache/jupyter-with-jenkins/jenkins-tmp && \
    chown $NB_USER /var/cache/jupyter-with-jenkins/jenkins-war /var/cache/jupyter-with-jenkins/jenkins-tmp && \
    mkdir -p /usr/local/bin/before-notebook.d && \
    cp /opt/jupyter-with-jenkins/resource/conf/onboot/* /usr/local/bin/before-notebook.d/ && \
    chmod +x /usr/local/bin/before-notebook.d/* && \
    cp -fr /opt/jupyter-with-jenkins/resource/conf/supervisor /opt/

# Boot scripts to perform /usr/local/bin/before-notebook.d/* on JupyterHub
RUN mkdir -p /opt/jupyter-with-jenkins/original/bin/ && \
    mkdir -p /opt/jupyter-with-jenkins/bin/ && \
    mv /opt/conda/bin/jupyterhub-singleuser /opt/jupyter-with-jenkins/original/bin/jupyterhub-singleuser && \
    mv /opt/conda/bin/jupyter-notebook /opt/jupyter-with-jenkins/original/bin/jupyter-notebook && \
    mv /opt/conda/bin/jupyter-lab /opt/jupyter-with-jenkins/original/bin/jupyter-lab && \
    cp /opt/jupyter-with-jenkins/resource/conf/bin/jupyter* /opt/conda/bin/ && \
    cp /opt/jupyter-with-jenkins/resource/conf/bin/*.sh /opt/jupyter-with-jenkins/bin/ && \
    chmod +x /opt/conda/bin/jupyterhub-singleuser /opt/conda/bin/jupyter-notebook /opt/conda/bin/jupyter-lab \
        /opt/jupyter-with-jenkins/bin/*

# WebAuthn server for Using Passkey.ipynb
RUN cp -r /opt/jupyter-with-jenkins/resource/passkey-demo /opt/jupyter-with-jenkins/passkey-demo

# Configuration for Server Proxy
RUN cat /opt/jupyter-with-jenkins/resource/conf/jupyter_notebook_config.py >> $CONDA_DIR/etc/jupyter/jupyter_notebook_config.py
RUN chown $NB_USER /opt/jupyter-with-jenkins/resource/*.ipynb

USER $NB_USER

# Replace contents
RUN rm /home/$NB_USER/*.ipynb /home/$NB_USER/*.md && \
    rm -fr /home/$NB_USER/images /home/$NB_USER/resources && \
    cp /opt/jupyter-with-jenkins/resource/*.md /home/$NB_USER/ && \
    cp /opt/jupyter-with-jenkins/resource/*.ipynb /home/$NB_USER/ && \
    cp -fr /opt/jupyter-with-jenkins/resource/images /home/$NB_USER/
