FROM php:8.2-apache

# Enable Apache mod_rewrite
RUN a2enmod rewrite

# Increase PHP upload limits for camera/repair photos
RUN printf "upload_max_filesize = 20M\npost_max_size = 25M\n" > /usr/local/etc/php/conf.d/uploads.ini

WORKDIR /var/www/html

COPY . /var/www/html/

# Ensure SQLite data and upload directories exist and are writable by Apache
RUN mkdir -p /var/www/html/data /var/www/html/uploads/potholes /var/www/html/uploads/licenses /var/www/html/uploads/avatars \
    && chown -R www-data:www-data /var/www/html/data /var/www/html/uploads \
    && chmod -R 775 /var/www/html/data /var/www/html/uploads

EXPOSE 80

# Bind Apache to Render's dynamic PORT (defaults to 80 locally)
CMD ["sh", "-c", "PORT=${PORT:-80}; sed -i \"s/Listen 80/Listen ${PORT}/\" /etc/apache2/ports.conf && sed -i \"s/:80>/:${PORT}>/\" /etc/apache2/sites-available/000-default.conf && exec apache2-foreground"]
