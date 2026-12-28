# jupyter-with-jenkins [![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/yacchin1205/jupyter-with-jenkins/master?urlpath=tree)
Jupyter with Jenkins to perform daily tasks easily

# Design

![Design](images/design.png)

# Getting started jupyter-with-jenkins with MyBinder

To launch jupyter-with-jenkins, simply click the binder button:
[![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/yacchin1205/jupyter-with-jenkins/master?urlpath=tree)

After Jupyter Notebook is open, you can open the Jenkins UI from the `jenkins` menu.

![jenkins button](images/jenkins.png)

## Using Selenium

The notebook [Using Selenium.ipynb](Using%20Selenium.ipynb) shows you how to use Selenium from Jupyter Notebook.

## Using Passkey

The notebook [Using Passkey.ipynb](Using%20Passkey.ipynb) shows you how to register a passkey with a virtual authenticator of Selenium, save it to a file, and log in with it in later runs. It runs against a WebAuthn demo server in the container ([passkey-demo](passkey-demo)), so it accesses no external site.

## Desktop

You can open a Linux desktop (XFCE) from the `Desktop` launcher. With `use_desktop = True` in [Using Passkey.ipynb](Using%20Passkey.ipynb), Chrome is shown on the desktop, so you can operate the browser by hand, e.g. for the first sign-up of a site.

Chrome on the desktop runs with `--no-sandbox`, as the default seccomp profile of Docker does not let Chrome create its sandbox. Use it only for sites you trust.

## Running notebook periodically

You can use [papermill](https://github.com/nteract/papermill) to let Jenkins execute your notebook.

```
# Move notebook directory
cd /home/jovyan/

# Execute notebook
papermill "Using Selenium.ipynb" "${WORKSPACE}/${BUILD_ID}.ipynb"
```

The container removes the files in `/tmp` and `/var/tmp` left unused for 10 days. If scheduled jobs fill the local storage faster than that, shorten it with the environment variable `CLEAN_TMP_MAX_AGE_MINUTES`, e.g. `-e CLEAN_TMP_MAX_AGE_MINUTES=1440` for a day.

# Deploy jupyter-with-jenkins to your environment

## On Your Docker Engine

Create a working directory and perform the following:

```
$ cd (working directory)
$ docker run -d -p 8888:8888 -v $(pwd):/home/jovyan --name jupyter-with-jenkins yacchin1205/jupyter-with-jenkins
```

Once this is done, jupyter-with-jenkins will start working on port 8888. Open `http://localhost:8888`.
When asked for a Token, use the `docker logs` to see the container's log.

```
$ docker logs jupyter-with-jenkins
...
    Or copy and paste one of these URLs:
        http://xxxxxxxxxxxx:8888/?token=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
     or http://127.0.0.1:8888/?token=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

Enter the `token string` part of the above `token=token string` into the browser.

To log in with a password instead, pass its hash in the environment variable `JUPYTER_HASHED_PASSWORD`, e.g. from a secret store of your container platform.
You can make the hash as follows; it asks for the password.

```
$ docker run --rm -it yacchin1205/jupyter-with-jenkins python -c "from jupyter_server.auth import passwd; print(passwd())"
```


## On Amazon Elastic Container Service

Jupyter Notebook [Run Container on AWS ECS.ipynb](Run%20Container%20on%20AWS%20ECS.ipynb) provides a way to run jupyter-with-jenkins container on the AWS Elastic Container Service.

![ECS](images/ecs.png)
